use parking_lot::{Condvar, Mutex};
use std::fs::{self, File};
use std::future::Future;
use std::io::{self, Read, Seek, SeekFrom, Write};
use std::path::PathBuf;
use std::pin::Pin;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use anyhow::{Context, Result};
use reqwest::Client;
use serde::Serialize;
use serde::de::DeserializeOwned;

pub type BoxFuture<'a, T> = Pin<Box<dyn Future<Output = T> + Send + 'a>>;
pub type RefreshUrlsFn = Arc<dyn Fn() -> BoxFuture<'static, Result<Vec<String>>> + Send + Sync>;

#[cfg(test)]
const CONNECT_TIMEOUT: Duration = Duration::from_secs(3);
#[cfg(not(test))]
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);

#[cfg(test)]
const CHUNK_STALL_TIMEOUT: Duration = Duration::from_secs(3);
#[cfg(not(test))]
const CHUNK_STALL_TIMEOUT: Duration = Duration::from_secs(12);

/// Порог предбуферизации перед стартом декодера (~32 КБ ≈ 0.8 сек при 320 kbps).
const PREBUFFER_BYTES: usize = 32 * 1024;
/// Размер заголовка трека, предзагружаемого для мгновенного старта при скипах в очереди.
pub const HEAD_PREFETCH_BYTES: usize = 64 * 1024;
/// Лимит дискового кэша аудио (1 ГБ).
const MAX_CACHE_BYTES: u64 = 1024 * 1024 * 1024;

fn cache_root() -> Option<PathBuf> {
    #[cfg(test)]
    {
        return Some(std::env::temp_dir().join("ymusic-unit-test-cache"));
    }
    #[cfg(not(test))]
    {
        dirs::cache_dir().map(|d| d.join("ymusic"))
    }
}

fn safe_track_id(track_id: &str) -> String {
    track_id
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '_' || c == '-' {
                c
            } else {
                '_'
            }
        })
        .collect()
}

pub fn track_path(track_id: &str) -> Option<PathBuf> {
    let safe = safe_track_id(track_id);
    cache_root().map(|d| d.join("tracks").join(format!("{safe}.mp3")))
}

fn offline_root() -> Option<PathBuf> {
    #[cfg(test)]
    {
        return Some(std::env::temp_dir().join("ymusic-unit-test-offline"));
    }
    #[cfg(not(test))]
    {
        dirs::data_local_dir().map(|d| d.join("ymusic").join("offline"))
    }
}

pub fn offline_bundle_dir(track_id: &str) -> Option<PathBuf> {
    let safe = safe_track_id(track_id);
    if safe.is_empty() {
        return None;
    }
    offline_root().map(|d| d.join(safe))
}

fn legacy_offline_track_path(track_id: &str) -> Option<PathBuf> {
    let name = format!("{:x}.mp3", md5::compute(track_id.as_bytes()));
    offline_root().map(|d| d.join(name))
}

/// Explicit offline downloads live in structured per-track bundle directories:
/// `~/.local/share/ymusic/offline/<track_id>/{audio.mp3, metadata.json, cover.jpg}`.
pub fn offline_track_path(track_id: &str) -> Option<PathBuf> {
    offline_bundle_dir(track_id).map(|d| d.join("audio.mp3"))
}

pub fn offline_metadata_path(track_id: &str) -> Option<PathBuf> {
    offline_bundle_dir(track_id).map(|d| d.join("metadata.json"))
}

pub fn offline_cover_path(track_id: &str) -> Option<PathBuf> {
    offline_bundle_dir(track_id).map(|d| d.join("cover.jpg"))
}

pub fn offline_cover_url(track_id: &str) -> Option<String> {
    let path = offline_cover_path(track_id)?;
    let meta = fs::metadata(&path).ok()?;
    if meta.is_file() && meta.len() > 128 {
        Some(format!("file://{}", path.to_string_lossy()))
    } else {
        None
    }
}

pub fn is_offline(track_id: &str) -> bool {
    offline_track_path(track_id)
        .and_then(|p| fs::metadata(p).ok())
        .is_some_and(|m| m.len() > 1024)
        || legacy_offline_track_path(track_id)
            .and_then(|p| fs::metadata(p).ok())
            .is_some_and(|m| m.len() > 1024)
}

/// Автоматически мигрирует старые плоские файлы `<md5>.mp3` + `<md5>.json` в пакеты `<track_id>/`.
pub fn migrate_legacy_offline_files() {
    let Some(root) = offline_root() else { return };
    let Ok(entries) = fs::read_dir(&root) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        if !path.is_file() || path.extension().is_none_or(|ext| ext != "json") {
            continue;
        }
        let Ok(data) = fs::read(&path) else { continue };
        let Ok(track) = serde_json::from_slice::<crate::api::Track>(&data) else {
            continue;
        };
        let legacy_mp3 = path.with_extension("mp3");
        let Some(bundle_dir) = offline_bundle_dir(&track.id) else {
            continue;
        };
        if fs::create_dir_all(&bundle_dir).is_err() {
            continue;
        }
        let target_audio = bundle_dir.join("audio.mp3");
        let target_meta = bundle_dir.join("metadata.json");
        if legacy_mp3.is_file() && !target_audio.exists() {
            let _ = fs::rename(&legacy_mp3, &target_audio);
        } else if legacy_mp3.is_file() && target_audio.exists() {
            let _ = fs::remove_file(&legacy_mp3);
        }
        if !target_meta.exists() {
            let _ = fs::rename(&path, &target_meta);
        } else {
            let _ = fs::remove_file(&path);
        }
    }
}

pub fn save_offline_metadata(track: &crate::api::Track) -> Result<()> {
    let path =
        offline_metadata_path(&track.id).ok_or_else(|| anyhow::anyhow!("нет каталога данных"))?;
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    static SEQ: AtomicU64 = AtomicU64::new(0);
    let tmp = path.with_extension(format!(
        "{}-{}.json.tmp",
        std::process::id(),
        SEQ.fetch_add(1, Ordering::Relaxed)
    ));
    fs::write(&tmp, serde_json::to_vec_pretty(track)?)?;
    fs::rename(tmp, path)?;
    Ok(())
}

pub async fn download_offline_cover(http: &Client, track: &crate::api::Track) {
    let Some(cover_dest) = offline_cover_path(&track.id) else {
        return;
    };
    if fs::metadata(&cover_dest).is_ok_and(|m| m.is_file() && m.len() > 128) {
        return;
    }
    let Some(url) = track.cover_url(400) else {
        return;
    };
    if let Some(parent) = cover_dest.parent() {
        let _ = tokio::fs::create_dir_all(parent).await;
    }
    if let Ok(bytes) = fetch_cover(http, &url).await
        && bytes.len() > 128
    {
        let tmp = cover_dest.with_extension("jpg.tmp");
        if tokio::fs::write(&tmp, &bytes).await.is_ok() {
            let _ = tokio::fs::rename(&tmp, &cover_dest).await;
        }
    }
}

pub fn offline_tracks() -> Result<(Vec<crate::api::Track>, u64)> {
    migrate_legacy_offline_files();
    let dir = offline_root().ok_or_else(|| anyhow::anyhow!("нет каталога данных"))?;
    let entries = match fs::read_dir(dir) {
        Ok(entries) => entries,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok((Vec::new(), 0)),
        Err(e) => return Err(e.into()),
    };
    let mut tracks = Vec::new();
    let mut size = 0;
    for entry in entries.flatten() {
        let entry_path = entry.path();
        if entry_path.is_dir() {
            let meta_path = entry_path.join("metadata.json");
            let audio_path = entry_path.join("audio.mp3");
            let Ok(data) = fs::read(&meta_path) else {
                continue;
            };
            let Ok(mut track) = serde_json::from_slice::<crate::api::Track>(&data) else {
                continue;
            };
            let Ok(meta) = fs::metadata(&audio_path) else {
                continue;
            };
            if meta.len() <= 1024 {
                continue;
            }
            size += meta.len();
            track.available = true;
            tracks.push(track);
        }
    }
    tracks.sort_by(|a, b| a.artists.cmp(&b.artists).then(a.title.cmp(&b.title)));
    Ok((tracks, size))
}

/// Older downloads have audio only. Recover their metadata from cached lists.
pub fn recover_offline_metadata(known: &[crate::api::Track]) {
    migrate_legacy_offline_files();
    fn recover(track: &crate::api::Track) {
        if let Some(legacy_mp3) = legacy_offline_track_path(&track.id)
            && legacy_mp3.is_file()
            && let Some(new_audio) = offline_track_path(&track.id)
        {
            if let Some(parent) = new_audio.parent() {
                let _ = fs::create_dir_all(parent);
            }
            if !new_audio.exists() {
                let _ = fs::rename(&legacy_mp3, &new_audio);
            }
        }
        if is_offline(&track.id) && offline_metadata_path(&track.id).is_some_and(|p| !p.exists()) {
            let _ = save_offline_metadata(track);
        }
    }
    for track in known {
        recover(track);
    }
    let Some(dir) = cache_root().map(|p| p.join("views")) else {
        return;
    };
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let Ok(bytes) = fs::read(entry.path()) else {
            continue;
        };
        let Ok(view) = serde_json::from_slice::<serde_json::Value>(&bytes) else {
            continue;
        };
        if let Some(tracks) = view.get("tracks").and_then(|v| v.as_array()) {
            for value in tracks {
                if let Ok(track) = serde_json::from_value::<crate::api::Track>(value.clone()) {
                    recover(&track);
                }
            }
        }
    }
}

pub fn remove_offline(track_id: &str) -> Result<()> {
    if let Some(bundle_dir) = offline_bundle_dir(track_id)
        && bundle_dir.exists()
    {
        let _ = fs::remove_dir_all(&bundle_dir);
    }
    if let Some(legacy_path) = legacy_offline_track_path(track_id) {
        let _ = fs::remove_file(&legacy_path);
        let _ = fs::remove_file(legacy_path.with_extension("json"));
    }
    Ok(())
}

fn cover_path(url: &str) -> Option<PathBuf> {
    let hash = md5::compute(url.as_bytes());
    cache_root().map(|d| d.join("covers").join(format!("{hash:x}.img")))
}

fn view_cache_path(key: &str) -> Option<PathBuf> {
    let hash = md5::compute(key.as_bytes());
    cache_root().map(|d| d.join("views").join(format!("{hash:x}.json")))
}

pub fn save_view<T: Serialize>(key: &str, value: &T) {
    let Some(path) = view_cache_path(key) else {
        return;
    };
    let Some(dir) = path.parent() else { return };
    if fs::create_dir_all(dir).is_err() {
        return;
    }
    if let Ok(bytes) = serde_json::to_vec(value) {
        let _ = fs::write(path, bytes);
    }
}

pub fn load_view<T: DeserializeOwned>(key: &str) -> Option<T> {
    let path = view_cache_path(key)?;
    let bytes = fs::read(path).ok()?;
    serde_json::from_slice(&bytes).ok()
}

pub fn remove_view(key: &str) {
    if let Some(path) = view_cache_path(key) {
        let _ = fs::remove_file(path);
    }
}

pub fn read_cached_cover(url: &str) -> Option<Vec<u8>> {
    let path = cover_path(url)?;
    let bytes = fs::read(path).ok()?;
    (!bytes.is_empty()).then_some(bytes)
}

/// Возвращает локальный `file://` URL обложки (из офлайн-пакета трека или дискового кэша обложек),
/// либо исходный сетевой URL.
pub fn resolve_track_cover_url(track: &crate::api::Track, size: u32) -> String {
    if let Some(local) = offline_cover_url(&track.id) {
        return local;
    }
    if let Some(url400) = track.cover_url(400)
        && let Some(path) = cover_path(&url400)
        && fs::metadata(&path).is_ok_and(|m| m.is_file() && m.len() > 128)
    {
        return format!("file://{}", path.to_string_lossy());
    }
    if let Some(url) = track.cover_url(size) {
        if let Some(path) = cover_path(&url)
            && fs::metadata(&path).is_ok_and(|m| m.is_file() && m.len() > 128)
        {
            return format!("file://{}", path.to_string_lossy());
        }
        return url;
    }
    String::new()
}

/// Если трек уже закэширован на диске — возвращает открытый файл и его длину.
pub fn open_cached_track(track_id: &str) -> Option<(File, u64)> {
    if let Some(path) = offline_track_path(track_id)
        && let Ok(file) = File::open(path)
        && let Ok(meta) = file.metadata()
        && meta.len() > 1024
    {
        return Some((file, meta.len()));
    }
    if let Some(path) = legacy_offline_track_path(track_id)
        && let Ok(file) = File::open(path)
        && let Ok(meta) = file.metadata()
        && meta.len() > 1024
    {
        return Some((file, meta.len()));
    }
    let path = track_path(track_id)?;
    let file = File::open(&path).ok()?;
    let len = file.metadata().ok()?.len();
    if len > 1024 {
        Some((file, len))
    } else {
        let _ = fs::remove_file(path);
        None
    }
}

pub fn is_track_cached(track_id: &str) -> bool {
    is_offline(track_id)
        || track_path(track_id)
            .and_then(|p| fs::metadata(p).ok())
            .is_some_and(|m| m.len() > 1024)
}

/// Удаляет временный кэш-файл трека (не затрагивая офлайн-загрузки пользователя).
pub fn invalidate_cached_track(track_id: &str) {
    if let Some(path) = track_path(track_id) {
        let _ = fs::remove_file(path);
    }
}

fn is_auth_expired_status(code: u16) -> bool {
    code == 401 || code == 403 || code == 410
}

fn is_retryable_http_status(code: u16) -> bool {
    is_auth_expired_status(code)
        || code == 408
        || code == 429
        || code == 500
        || code == 502
        || code == 503
        || code == 504
}

fn retry_backoff_delay(round: u32) -> Duration {
    #[cfg(test)]
    {
        Duration::from_millis(15 * u64::from(round.min(4) + 1))
    }
    #[cfg(not(test))]
    {
        let base_ms: u64 = match round {
            0 => 250,
            1 => 650,
            2 => 1400,
            3 => 2800,
            _ => 5000,
        };
        let jitter = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| u64::from(d.subsec_nanos() % 180))
            .unwrap_or(0);
        Duration::from_millis(base_ms + jitter)
    }
}

struct UrlPool {
    urls: Vec<String>,
    idx: usize,
    round: u32,
    refresh: Option<RefreshUrlsFn>,
    refreshes_left: u8,
}

impl UrlPool {
    fn new(urls: Vec<String>, refresh: Option<RefreshUrlsFn>) -> Self {
        let mut deduped = Vec::with_capacity(urls.len());
        for u in urls {
            let t = u.trim();
            if !t.is_empty() && !deduped.iter().any(|x| x == t) {
                deduped.push(t.to_string());
            }
        }
        Self {
            urls: deduped,
            idx: 0,
            round: 0,
            refresh,
            refreshes_left: 2,
        }
    }

    fn current(&self) -> Option<&str> {
        self.urls.get(self.idx).map(String::as_str)
    }

    async fn advance(&mut self, auth_expired: bool) -> Duration {
        if auth_expired && self.try_refresh().await {
            #[cfg(test)]
            return Duration::from_millis(10);
            #[cfg(not(test))]
            return Duration::from_millis(60);
        }
        if self.urls.len() > 1 && self.idx + 1 < self.urls.len() {
            self.idx += 1;
            #[cfg(test)]
            return Duration::from_millis(10);
            #[cfg(not(test))]
            return Duration::from_millis(100);
        }
        self.idx = 0;
        let delay = retry_backoff_delay(self.round);
        self.round = self.round.saturating_add(1);
        let _ = self.try_refresh().await;
        delay
    }

    async fn try_refresh(&mut self) -> bool {
        if self.refreshes_left == 0 {
            return false;
        }
        let Some(ref refresh_fn) = self.refresh else {
            return false;
        };
        self.refreshes_left -= 1;
        if let Ok(fresh) = (refresh_fn)().await {
            let mut deduped = Vec::with_capacity(fresh.len());
            for u in fresh {
                let t = u.trim();
                if !t.is_empty() && !deduped.iter().any(|x| x == t) {
                    deduped.push(t.to_string());
                }
            }
            if !deduped.is_empty() {
                self.urls = deduped;
                self.idx = 0;
                return true;
            }
        }
        false
    }
}

fn parse_content_range(raw: &str) -> Option<(u64, u64, Option<u64>)> {
    let trimmed = raw.trim();
    let rest = trimmed
        .strip_prefix("bytes ")
        .or_else(|| trimmed.strip_prefix("BYTES "))?;
    let (range_part, total_part) = rest.trim().split_once('/')?;
    let (start_s, end_s) = range_part.trim().split_once('-')?;
    let start: u64 = start_s.trim().parse().ok()?;
    let end: u64 = end_s.trim().parse().ok()?;
    if end < start {
        return None;
    }
    let total = if total_part.trim() == "*" {
        None
    } else {
        let t: u64 = total_part.trim().parse().ok()?;
        if end >= t {
            return None;
        }
        Some(t)
    };
    Some((start, end, total))
}

fn validate_partial_response(
    resp: &reqwest::Response,
    offset: u64,
    expected_total: Option<u64>,
) -> Option<Option<u64>> {
    if resp.status() != reqwest::StatusCode::PARTIAL_CONTENT {
        return None;
    }
    if let Some(cr_val) = resp.headers().get(reqwest::header::CONTENT_RANGE) {
        let cr_str = cr_val.to_str().ok()?;
        let (start, _end, total) = parse_content_range(cr_str)?;
        if start != offset {
            return None;
        }
        if let (Some(exp), Some(tot)) = (expected_total, total)
            && exp != tot
        {
            return None;
        }
        return Some(total.or(expected_total));
    }
    let rem = resp.content_length();
    if let (Some(exp), Some(cl)) = (expected_total, rem)
        && offset.saturating_add(cl) != exp
    {
        return None;
    }
    Some(expected_total.or_else(|| rem.map(|cl| offset.saturating_add(cl))))
}

pub fn save_track(track_id: &str, bytes: &[u8]) {
    if bytes.len() <= 1024 {
        return;
    }
    let Some(path) = track_path(track_id) else {
        return;
    };
    let Some(dir) = path.parent() else { return };
    if fs::create_dir_all(dir).is_err() {
        return;
    }
    // Уникальное имя: стрим и предзагрузка могут сохранять один трек одновременно
    static SEQ: AtomicU64 = AtomicU64::new(0);
    let tmp = path.with_extension(format!(
        "{}-{}.part",
        std::process::id(),
        SEQ.fetch_add(1, Ordering::Relaxed)
    ));
    if let Err(err) = fs::write(&tmp, bytes) {
        let _ = fs::remove_file(&tmp);
        eprintln!("[ymusic::cache] не удалось записать кэш трека {track_id}: {err}");
        return;
    }
    if let Err(err) = fs::rename(&tmp, &path) {
        let _ = fs::remove_file(&tmp);
        eprintln!("[ymusic::cache] не удалось сохранить кэш трека {track_id}: {err}");
        return;
    }
    trim_cache(dir);
}

/// Stream to a sibling file using bounded buffers; publish only a complete file.
pub async fn download_to_file(http: &Client, url: &str, path: &std::path::Path) -> Result<()> {
    download_to_file_resilient(http, vec![url.to_string()], None, path).await
}

/// Устойчивая загрузка аудиофайла с поддержкой переключения зеркал CDN, обновления протухших
/// ссылок и докачки через `Range` при сетевых обрывах.
pub async fn download_to_file_resilient(
    http: &Client,
    urls: Vec<String>,
    refresh_urls: Option<RefreshUrlsFn>,
    path: &std::path::Path,
) -> Result<()> {
    use tokio::io::{AsyncSeekExt, AsyncWriteExt};
    const LIMIT: u64 = 128 * 1024 * 1024;
    const MAX_CONSECUTIVE_RETRIES: u8 = 5;
    const MAX_TOTAL_RETRIES: u8 = 16;

    let mut pool = UrlPool::new(urls, refresh_urls);
    anyhow::ensure!(pool.current().is_some(), "нет ссылки для скачивания трека");

    if let Some(parent) = path.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    static SEQ: AtomicU64 = AtomicU64::new(0);
    let tmp = path.with_extension(format!(
        "{}-{}.part",
        std::process::id(),
        SEQ.fetch_add(1, Ordering::Relaxed)
    ));
    // Also remove an unfinished download if its async task is cancelled.
    struct PartialFile(PathBuf);
    impl Drop for PartialFile {
        fn drop(&mut self) {
            let _ = fs::remove_file(&self.0);
        }
    }
    let _partial = PartialFile(tmp.clone());
    let mut file = tokio::fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&tmp)
        .await?;

    let mut received = 0u64;
    let mut expected: Option<u64> = None;
    let mut consecutive_retries = 0u8;
    let mut total_retries = 0u8;
    let mut last_err: Option<anyhow::Error>;

    loop {
        let Some(cur_url) = pool.current().map(str::to_string) else {
            anyhow::bail!("нет доступных зеркал для скачивания трека");
        };

        let mut req = http.get(&cur_url);
        if received > 0 {
            req = req.header(reqwest::header::RANGE, format!("bytes={received}-"));
        }

        let send_res = tokio::time::timeout(CONNECT_TIMEOUT, req.send()).await;
        let mut response = match send_res {
            Ok(Ok(resp)) => {
                let status = resp.status();
                let code = status.as_u16();
                if received > 0 && status == reqwest::StatusCode::PARTIAL_CONTENT {
                    if let Some(updated_total) =
                        validate_partial_response(&resp, received, expected)
                    {
                        expected = updated_total;
                        resp
                    } else {
                        // Несовпадение размера/смещения (например, фоллбэк на другой битрейт) — качаем с нуля
                        file.seek(SeekFrom::Start(0)).await?;
                        file.set_len(0).await?;
                        received = 0;
                        expected = None;
                        last_err = Some(anyhow::anyhow!("несовпадение диапазона при докачке"));
                        if consecutive_retries >= MAX_CONSECUTIVE_RETRIES
                            || total_retries >= MAX_TOTAL_RETRIES
                        {
                            return Err(last_err.unwrap());
                        }
                        consecutive_retries += 1;
                        total_retries += 1;
                        let delay = pool.advance(false).await;
                        tokio::time::sleep(delay).await;
                        continue;
                    }
                } else if status == reqwest::StatusCode::OK {
                    if received > 0 {
                        file.seek(SeekFrom::Start(0)).await?;
                        file.set_len(0).await?;
                        received = 0;
                    }
                    expected = resp.content_length();
                    resp
                } else {
                    let auth_exp = is_auth_expired_status(code);
                    let err = anyhow::anyhow!("HTTP {code} при загрузке аудио");
                    if !is_retryable_http_status(code)
                        && pool.urls.len() <= 1
                        && pool.refresh.is_none()
                    {
                        return Err(err);
                    }
                    last_err = Some(err);
                    if consecutive_retries >= MAX_CONSECUTIVE_RETRIES
                        || total_retries >= MAX_TOTAL_RETRIES
                    {
                        return Err(last_err.unwrap());
                    }
                    consecutive_retries += 1;
                    total_retries += 1;
                    let delay = pool.advance(auth_exp).await;
                    tokio::time::sleep(delay).await;
                    continue;
                }
            }
            Ok(Err(e)) => {
                if e.is_connect() {
                    crate::dns::invalidate_network_cache();
                }
                last_err = Some(e.into());
                if consecutive_retries >= MAX_CONSECUTIVE_RETRIES
                    || total_retries >= MAX_TOTAL_RETRIES
                {
                    return Err(last_err.unwrap());
                }
                consecutive_retries += 1;
                total_retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
            Err(_) => {
                crate::dns::invalidate_network_cache();
                last_err = Some(anyhow::anyhow!("таймаут подключения при загрузке аудио"));
                if consecutive_retries >= MAX_CONSECUTIVE_RETRIES
                    || total_retries >= MAX_TOTAL_RETRIES
                {
                    return Err(last_err.unwrap());
                }
                consecutive_retries += 1;
                total_retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
        };

        anyhow::ensure!(expected.is_none_or(|n| n <= LIMIT), "файл превышает 128 МБ");

        let mut bytes_this_leg = 0u64;
        let mut stream_err: Option<anyhow::Error> = None;
        loop {
            match tokio::time::timeout(CHUNK_STALL_TIMEOUT, response.chunk()).await {
                Ok(Ok(Some(chunk))) => {
                    let n = chunk.len() as u64;
                    received += n;
                    bytes_this_leg += n;
                    anyhow::ensure!(received <= LIMIT, "файл превышает 128 МБ");
                    file.write_all(&chunk).await?;
                    if bytes_this_leg >= 64 * 1024 {
                        consecutive_retries = 0;
                    }
                }
                Ok(Ok(None)) => break,
                Ok(Err(e)) => {
                    stream_err = Some(e.into());
                    break;
                }
                Err(_) => {
                    stream_err = Some(anyhow::anyhow!("таймаут чтения аудиопотока"));
                    break;
                }
            }
        }

        let incomplete =
            stream_err.is_some() || expected.is_some_and(|n| received < n) || received <= 1024;
        if !incomplete {
            break;
        }

        last_err = Some(stream_err.unwrap_or_else(|| {
            if received <= 1024 {
                anyhow::anyhow!("сервер вернул пустой аудиофайл")
            } else {
                anyhow::anyhow!("аудиофайл загружен не полностью")
            }
        }));
        if consecutive_retries >= MAX_CONSECUTIVE_RETRIES || total_retries >= MAX_TOTAL_RETRIES {
            return Err(last_err.unwrap());
        }
        consecutive_retries += 1;
        total_retries += 1;
        let delay = pool.advance(false).await;
        tokio::time::sleep(delay).await;
    }

    anyhow::ensure!(received > 1024, "сервер вернул пустой аудиофайл");
    anyhow::ensure!(
        expected.is_none_or(|n| n == received),
        "аудиофайл загружен не полностью"
    );
    file.flush().await?;
    file.sync_all().await?;
    drop(file);
    tokio::fs::rename(&tmp, path).await?;
    Ok(())
}

pub fn trim_track_cache() {
    if let Some(dir) = cache_root().map(|p| p.join("tracks")) {
        trim_cache(&dir);
    }
}

pub fn clear_track_cache() {
    let Some(dir) = cache_root().map(|p| p.join("tracks")) else {
        return;
    };
    if let Ok(rd) = fs::read_dir(&dir) {
        for entry in rd.flatten() {
            let _ = fs::remove_file(entry.path());
        }
    }
}

#[cfg(test)]
mod download_tests {
    use super::*;

    #[test]
    fn offline_metadata_round_trip_and_removal() {
        let id = format!("offline-test-{}", std::process::id());
        let track = crate::api::Track {
            id: id.clone(),
            title: "Offline test".into(),
            artists: "Test artist".into(),
            album_id: None,
            album_title: String::new(),
            artist_id: None,
            artist_links: Vec::new(),
            duration_ms: 1000,
            cover_uri: None,
            available: false,
            has_sync_lyrics: false,
            has_text_lyrics: false,
            r128_i: None,
            r128_tp: None,
            is_ai: false,
        };
        let path = offline_track_path(&id).unwrap();
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, vec![42; 2048]).unwrap();
        save_offline_metadata(&track).unwrap();
        let (tracks, size) = offline_tracks().unwrap();
        let loaded = tracks.iter().find(|t| t.id == id).unwrap();
        assert_eq!(loaded.title, "Offline test");
        assert!(loaded.available);
        assert!(size >= 2048);
        assert!(is_offline(&id));
        assert_eq!(open_cached_track(&id).unwrap().1, 2048);
        remove_offline(&id).unwrap();
        assert!(!is_offline(&id));
        assert!(!path.with_extension("json").exists());
        assert!(!offline_tracks().unwrap().0.iter().any(|t| t.id == id));
    }

    // EOF is signalled before the background writer syncs and renames the file.
    fn wait_for_cached_track(track_id: &str) {
        let start = std::time::Instant::now();
        while !is_track_cached(track_id) {
            assert!(
                start.elapsed() < Duration::from_secs(5),
                "cache file was not published for {track_id}"
            );
            std::thread::sleep(Duration::from_millis(10));
        }
    }

    fn run_response(body: Vec<u8>, declared: usize) -> (Result<()>, PathBuf) {
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/audio", listener.local_addr().unwrap());
        let server = std::thread::spawn(move || {
            let (mut socket, _) = listener.accept().unwrap();
            let mut request = [0; 4096];
            let _ = socket.read(&mut request);
            write!(
                socket,
                "HTTP/1.1 200 OK\r\nContent-Length: {declared}\r\nConnection: close\r\n\r\n"
            )
            .unwrap();
            socket.write_all(&body).unwrap();
        });
        static SEQ: AtomicU64 = AtomicU64::new(0);
        let dir = std::env::temp_dir().join(format!(
            "ymusic-download-test-{}-{}",
            std::process::id(),
            SEQ.fetch_add(1, Ordering::Relaxed)
        ));
        fs::create_dir_all(&dir).unwrap();
        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();
        let result = runtime.block_on(download_to_file(&client, &url, &dir.join("track.mp3")));
        server.join().unwrap();
        (result, dir)
    }

    #[test]
    fn publishes_complete_download() {
        let bytes = vec![42; 65536];
        let (result, dir) = run_response(bytes.clone(), bytes.len());
        result.unwrap();
        assert_eq!(fs::read(dir.join("track.mp3")).unwrap(), bytes);
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
        let _ = fs::remove_file(dir.join("track.mp3"));
        let _ = fs::remove_dir(dir);
    }

    #[test]
    fn corrupted_cache_files_return_cache_miss_without_panic() {
        let id = format!("corrupt-test-{}", std::process::id());
        // 1. Truncated/corrupted cached track (< 1024 bytes) -> cache miss and auto-cleanup
        if let Some(p) = track_path(&id) {
            if let Some(parent) = p.parent() {
                fs::create_dir_all(parent).unwrap();
            }
            fs::write(&p, b"not-enough-bytes").unwrap();
            assert!(open_cached_track(&id).is_none());
            assert!(!p.exists());
        }
        // 2. Corrupted JSON view cache -> returns None without panic
        let key = format!("corrupt-view-{}", std::process::id());
        if let Some(p) = view_cache_path(&key) {
            if let Some(parent) = p.parent() {
                fs::create_dir_all(parent).unwrap();
            }
            fs::write(&p, b"{broken json!!!").unwrap();
            assert!(load_view::<serde_json::Value>(&key).is_none());
            let _ = fs::remove_file(&p);
        }
        // 3. Corrupted offline metadata.json -> skipped cleanly by offline_tracks()
        if let Some(meta) = offline_metadata_path(&id) {
            if let Some(parent) = meta.parent() {
                fs::create_dir_all(parent).unwrap();
            }
            fs::write(&meta, b"{{invalid").unwrap();
            let (tracks, _) = offline_tracks().unwrap();
            assert!(!tracks.iter().any(|t| t.id == id));
            let _ = remove_offline(&id);
        }
    }

    #[test]
    fn rejects_partial_download_and_removes_temporary_file() {
        let (result, dir) = run_response(vec![42; 2048], 4096);
        assert!(result.is_err());
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 0);
        fs::remove_dir(dir).unwrap();
    }

    #[test]
    fn resumes_interrupted_file_download_via_range_and_rotates_mirrors() {
        let payload: Vec<u8> = (0..131_072usize).map(|i| (i % 251) as u8).collect();
        let dead_listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let dead_url = format!("http://{}/audio", dead_listener.local_addr().unwrap());
        let dead_srv = std::thread::spawn(move || {
            if let Ok((mut sock, _)) = dead_listener.accept() {
                let mut req = [0u8; 2048];
                let _ = sock.read(&mut req);
                let _ = write!(
                    sock,
                    "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                );
            }
        });

        let good_listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let good_url = format!("http://{}/audio", good_listener.local_addr().unwrap());
        let payload_srv = payload.clone();
        let good_srv = std::thread::spawn(move || {
            // 1-й запрос: отдаём только первые 40000 байт и рвём соединение
            let (mut s1, _) = good_listener.accept().unwrap();
            let mut req1 = [0u8; 4096];
            let _ = s1.read(&mut req1);
            write!(
                s1,
                "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                payload_srv.len()
            )
            .unwrap();
            s1.write_all(&payload_srv[..40_000]).unwrap();
            drop(s1);

            // 2-й запрос: ожидаем Range: bytes=40000- и отдаём хвост через 206 Partial Content
            let (mut s2, _) = good_listener.accept().unwrap();
            let mut req2 = [0u8; 4096];
            let n = s2.read(&mut req2).unwrap();
            let req_str = String::from_utf8_lossy(&req2[..n]);
            assert!(
                req_str.to_ascii_lowercase().contains("range: bytes=40000-"),
                "unexpected request: {req_str}"
            );
            let rem = &payload_srv[40_000..];
            write!(
                s2,
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 40000-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                payload_srv.len() - 1,
                payload_srv.len(),
                rem.len()
            )
            .unwrap();
            s2.write_all(rem).unwrap();
        });

        let dir = std::env::temp_dir().join(format!("ymusic-range-dl-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let dest = dir.join("resumed.mp3");

        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();
        rt.block_on(download_to_file_resilient(
            &client,
            vec![dead_url, good_url],
            None,
            &dest,
        ))
        .unwrap();

        dead_srv.join().unwrap();
        good_srv.join().unwrap();
        assert_eq!(fs::read(&dest).unwrap(), payload);
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn refreshes_expired_403_url_during_download() {
        let payload: Vec<u8> = (0..16_384usize).map(|i| (i % 199) as u8).collect();
        let expired_listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let expired_url = format!("http://{}/expired", expired_listener.local_addr().unwrap());
        let exp_srv = std::thread::spawn(move || {
            if let Ok((mut sock, _)) = expired_listener.accept() {
                let mut req = [0u8; 2048];
                let _ = sock.read(&mut req);
                let _ = write!(
                    sock,
                    "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                );
            }
        });

        let fresh_listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let fresh_url = format!("http://{}/fresh", fresh_listener.local_addr().unwrap());
        let payload_srv = payload.clone();
        let fresh_srv = std::thread::spawn(move || {
            let (mut sock, _) = fresh_listener.accept().unwrap();
            let mut req = [0u8; 2048];
            let _ = sock.read(&mut req);
            write!(
                sock,
                "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                payload_srv.len()
            )
            .unwrap();
            sock.write_all(&payload_srv).unwrap();
        });

        let refreshes = Arc::new(AtomicU64::new(0));
        let refreshes_cl = refreshes.clone();
        let fresh_url_cl = fresh_url.clone();
        let refresh_fn: RefreshUrlsFn = Arc::new(move || {
            refreshes_cl.fetch_add(1, Ordering::SeqCst);
            let u = fresh_url_cl.clone();
            Box::pin(async move { Ok(vec![u]) })
        });

        let dir = std::env::temp_dir().join(format!("ymusic-refresh-dl-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let dest = dir.join("refreshed.mp3");

        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();
        rt.block_on(download_to_file_resilient(
            &client,
            vec![expired_url],
            Some(refresh_fn),
            &dest,
        ))
        .unwrap();

        exp_srv.join().unwrap();
        fresh_srv.join().unwrap();
        assert_eq!(refreshes.load(Ordering::SeqCst), 1);
        assert_eq!(fs::read(&dest).unwrap(), payload);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn stream_track_resumes_mid_stream_and_never_caches_truncated_eof() {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();

        // 1. Успешная докачка после обрыва в середине потока (после PREBUFFER_BYTES)
        let full_audio: Vec<u8> = (0..200_000usize).map(|i| (i % 253) as u8).collect();
        let ok_id = format!("stream-resume-ok-{}", std::process::id());
        invalidate_cached_track(&ok_id);

        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/stream", listener.local_addr().unwrap());
        let srv_audio = full_audio.clone();
        let srv = std::thread::spawn(move || {
            let (mut s1, _) = listener.accept().unwrap();
            let mut buf1 = [0u8; 4096];
            let _ = s1.read(&mut buf1);
            write!(
                s1,
                "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                srv_audio.len()
            )
            .unwrap();
            s1.write_all(&srv_audio[..110_000]).unwrap();
            drop(s1);

            let (mut s2, _) = listener.accept().unwrap();
            let mut buf2 = [0u8; 4096];
            let n = s2.read(&mut buf2).unwrap();
            let req_s = String::from_utf8_lossy(&buf2[..n]);
            assert!(req_s.to_ascii_lowercase().contains("range: bytes=110000-"));
            let tail = &srv_audio[110_000..];
            write!(
                s2,
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 110000-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                srv_audio.len() - 1,
                srv_audio.len(),
                tail.len()
            )
            .unwrap();
            s2.write_all(tail).unwrap();
        });

        let mut reader = rt
            .block_on(stream_track(client.clone(), url, ok_id.clone()))
            .unwrap();
        let mut collected = Vec::new();
        reader.read_to_end(&mut collected).unwrap();
        srv.join().unwrap();
        assert_eq!(collected, full_audio);
        wait_for_cached_track(&ok_id);
        invalidate_cached_track(&ok_id);

        // 2. Неисправимый обрыв после предбуфера НЕ должен сохранять обрезанный трек в кэш!
        let bad_id = format!("stream-trunc-bad-{}", std::process::id());
        invalidate_cached_track(&bad_id);
        let bad_listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let bad_url = format!("http://{}/trunc", bad_listener.local_addr().unwrap());
        let bad_srv = std::thread::spawn(move || {
            let (mut s1, _) = bad_listener.accept().unwrap();
            let mut buf = [0u8; 4096];
            let _ = s1.read(&mut buf);
            write!(
                s1,
                "HTTP/1.1 200 OK\r\nContent-Length: 200000\r\nConnection: close\r\n\r\n"
            )
            .unwrap();
            s1.write_all(&vec![7u8; 110_000]).unwrap();
            // Все последующие попытки докачки отклоняем (сервер падает сразу после drop bad_listener)
        });

        let mut bad_reader = rt
            .block_on(stream_track(client, bad_url, bad_id.clone()))
            .unwrap();
        let mut partial_out = Vec::new();
        let read_res = bad_reader.read_to_end(&mut partial_out);
        bad_srv.join().unwrap();
        assert!(read_res.is_err());
        assert!(!is_track_cached(&bad_id));
        if let Some(p) = track_path(&bad_id) {
            assert!(!p.exists());
        }
    }

    #[test]
    fn prefetch_head_and_stream_from_head_resumes_and_caches() {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();

        let full_audio: Vec<u8> = (0..180_000usize).map(|i| ((i * 7) % 251) as u8).collect();
        let track_id = format!("head-resume-ok-{}", std::process::id());
        invalidate_cached_track(&track_id);

        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/head", listener.local_addr().unwrap());
        let srv_audio = full_audio.clone();
        let srv = std::thread::spawn(move || {
            let (mut s1, _) = listener.accept().unwrap();
            let mut buf1 = [0u8; 4096];
            let n1 = s1.read(&mut buf1).unwrap();
            let req1 = String::from_utf8_lossy(&buf1[..n1]);
            assert!(req1.to_ascii_lowercase().contains("range: bytes=0-65535"));
            let head = &srv_audio[..HEAD_PREFETCH_BYTES];
            write!(
                s1,
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 0-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                HEAD_PREFETCH_BYTES - 1,
                srv_audio.len(),
                head.len()
            )
            .unwrap();
            s1.write_all(head).unwrap();
            drop(s1);

            let (mut s2, _) = listener.accept().unwrap();
            let mut buf2 = [0u8; 4096];
            let n2 = s2.read(&mut buf2).unwrap();
            let req2 = String::from_utf8_lossy(&buf2[..n2]);
            assert!(req2.to_ascii_lowercase().contains("range: bytes=65536-"));
            let tail = &srv_audio[HEAD_PREFETCH_BYTES..];
            write!(
                s2,
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 65536-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                srv_audio.len() - 1,
                srv_audio.len(),
                tail.len()
            )
            .unwrap();
            s2.write_all(tail).unwrap();
        });

        let head = rt
            .block_on(prefetch_track_head(&client, vec![url.clone()], None))
            .unwrap();
        assert_eq!(head.bytes.len(), HEAD_PREFETCH_BYTES);
        assert_eq!(head.total_len, Some(full_audio.len() as u64));
        assert!(!head.is_complete);

        let mut reader =
            stream_track_from_head(rt.handle(), client, vec![url], None, track_id.clone(), head);
        let mut collected = Vec::new();
        reader.read_to_end(&mut collected).unwrap();
        srv.join().unwrap();
        assert_eq!(collected, full_audio);
        wait_for_cached_track(&track_id);
        invalidate_cached_track(&track_id);
    }

    #[test]
    fn stream_from_head_handles_200_ok_continuation() {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();

        let full_audio: Vec<u8> = (0..140_000usize).map(|i| ((i * 13) % 249) as u8).collect();
        let track_id = format!("head-200-ok-{}", std::process::id());
        invalidate_cached_track(&track_id);

        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/full", listener.local_addr().unwrap());
        let srv_audio = full_audio.clone();
        let srv = std::thread::spawn(move || {
            let (mut s1, _) = listener.accept().unwrap();
            let mut buf1 = [0u8; 4096];
            let _ = s1.read(&mut buf1).unwrap();
            write!(
                s1,
                "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                srv_audio.len()
            )
            .unwrap();
            s1.write_all(&srv_audio).unwrap();
        });

        let head = PrefetchedHead {
            bytes: full_audio[..HEAD_PREFETCH_BYTES].to_vec(),
            total_len: Some(full_audio.len() as u64),
            is_complete: false,
        };
        let mut reader =
            stream_track_from_head(rt.handle(), client, vec![url], None, track_id.clone(), head);
        let mut collected = Vec::new();
        reader.read_to_end(&mut collected).unwrap();
        srv.join().unwrap();
        assert_eq!(collected, full_audio);
        wait_for_cached_track(&track_id);
        invalidate_cached_track(&track_id);
    }

    #[test]
    fn prefetch_head_small_complete_file() {
        let rt = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .build()
            .unwrap();
        let client = Client::builder().no_proxy().build().unwrap();

        let small_audio: Vec<u8> = (0..24_000usize).map(|i| (i % 199) as u8).collect();
        let track_id = format!("head-small-{}", std::process::id());
        invalidate_cached_track(&track_id);

        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/small", listener.local_addr().unwrap());
        let srv_audio = small_audio.clone();
        let srv = std::thread::spawn(move || {
            let (mut s1, _) = listener.accept().unwrap();
            let mut buf = [0u8; 4096];
            let _ = s1.read(&mut buf).unwrap();
            write!(
                s1,
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 0-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                srv_audio.len() - 1,
                srv_audio.len(),
                srv_audio.len()
            )
            .unwrap();
            s1.write_all(&srv_audio).unwrap();
        });

        let head = rt
            .block_on(prefetch_track_head(&client, vec![url.clone()], None))
            .unwrap();
        assert!(head.is_complete);
        assert_eq!(head.bytes, small_audio);
        assert_eq!(head.total_len, Some(small_audio.len() as u64));

        let mut reader =
            stream_track_from_head(rt.handle(), client, vec![url], None, track_id.clone(), head);
        assert!(reader.is_done());
        let mut collected = Vec::new();
        reader.read_to_end(&mut collected).unwrap();
        srv.join().unwrap();
        assert_eq!(collected, small_audio);
        assert!(is_track_cached(&track_id));
        invalidate_cached_track(&track_id);
    }
}

pub async fn fetch_cover(http: &Client, url: &str) -> Result<Vec<u8>> {
    if let Some(path) = cover_path(url)
        && let Ok(bytes) = fs::read(&path)
        && !bytes.is_empty()
    {
        return Ok(bytes);
    }
    let bytes = http
        .get(url)
        .send()
        .await?
        .error_for_status()?
        .bytes()
        .await?
        .to_vec();
    if let Some(path) = cover_path(url)
        && let Some(dir) = path.parent()
        && fs::create_dir_all(dir).is_ok()
    {
        let _ = fs::write(path, &bytes);
    }
    Ok(bytes)
}

fn trim_cache(dir: &std::path::Path) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    let mut files = Vec::new();
    let mut total = 0u64;
    for entry in entries.flatten() {
        let Ok(meta) = entry.metadata() else { continue };
        if !meta.is_file() || entry.path().extension().is_some_and(|e| e == "part") {
            continue;
        }
        let len = meta.len();
        let mtime = meta.modified().ok();
        total += len;
        files.push((entry.path(), len, mtime));
    }
    if total <= MAX_CACHE_BYTES {
        return;
    }
    files.sort_by_key(|(_, _, mtime)| *mtime);
    for (path, len, _) in files {
        if total <= MAX_CACHE_BYTES * 8 / 10 {
            break;
        }
        if fs::remove_file(path).is_ok() {
            total = total.saturating_sub(len);
        }
    }
}

struct StreamState {
    buf: Vec<u8>,
    total_len: Option<u64>,
    done: bool,
    error: Option<String>,
    /// Читатель больше не нужен (трек сменили): не блокировать аудиопоток ожиданием сети.
    cancelled: bool,
}

pub struct SharedStream {
    state: Mutex<StreamState>,
    cvar: Condvar,
}

pub struct PrefetchedHead {
    pub bytes: Vec<u8>,
    pub total_len: Option<u64>,
    pub is_complete: bool,
}

#[derive(Clone)]
pub struct StreamReader {
    shared: Arc<SharedStream>,
    pos: u64,
}

impl StreamReader {
    pub fn byte_len(&self) -> Option<u64> {
        self.shared.state.lock().total_len
    }

    pub fn is_done(&self) -> bool {
        let st = self.shared.state.lock();
        st.done && st.error.is_none()
    }

    pub fn reset_clone(&self) -> Self {
        Self {
            shared: self.shared.clone(),
            pos: 0,
        }
    }

    /// Прерывает ожидание данных. Фоновая загрузка продолжается и сохранит трек в кэш.
    pub fn cancel(&self) {
        self.shared.state.lock().cancelled = true;
        self.shared.cvar.notify_all();
    }
}

impl Read for StreamReader {
    fn read(&mut self, out: &mut [u8]) -> io::Result<usize> {
        if out.is_empty() {
            return Ok(0);
        }
        let mut st = self.shared.state.lock();
        loop {
            let pos = self.pos as usize;
            if pos < st.buf.len() {
                let avail = &st.buf[pos..];
                let n = avail.len().min(out.len());
                out[..n].copy_from_slice(&avail[..n]);
                self.pos += n as u64;
                return Ok(n);
            }
            if let Some(err) = &st.error {
                return Err(io::Error::other(err.clone()));
            }
            if st.done || st.cancelled {
                return Ok(0);
            }
            self.shared.cvar.wait(&mut st);
        }
    }
}

impl Seek for StreamReader {
    fn seek(&mut self, pos: SeekFrom) -> io::Result<u64> {
        let mut st = self.shared.state.lock();
        let target: i64 = match pos {
            SeekFrom::Start(offset) => offset as i64,
            SeekFrom::Current(delta) => self.pos as i64 + delta,
            SeekFrom::End(delta) => {
                let end = loop {
                    if let Some(len) = st.total_len {
                        break len;
                    }
                    if st.done || st.cancelled {
                        break st.buf.len() as u64;
                    }
                    if let Some(err) = &st.error {
                        return Err(io::Error::other(err.clone()));
                    }
                    self.shared.cvar.wait(&mut st);
                };
                end as i64 + delta
            }
        };
        if target < 0 {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "seek before start",
            ));
        }
        let target = target as u64;
        // Дожидаемся, пока буфер докачается хотя бы до целевой позиции (или поток завершится)
        while (st.buf.len() as u64) < target && !st.done && !st.cancelled && st.error.is_none() {
            self.shared.cvar.wait(&mut st);
        }
        self.pos = target;
        Ok(self.pos)
    }
}

/// Начинает потоковую загрузку `url`, дожидается первых `PREBUFFER_BYTES`
/// и возвращает `StreamReader`, пока остаток файла докачивается в фоне и пишется в кэш.
pub async fn stream_track(http: Client, url: String, track_id: String) -> Result<StreamReader> {
    stream_track_resilient(http, vec![url], None, track_id).await
}

/// Начинает потоковую загрузку с ротацией зеркал CDN, обновлением истёкших ссылок,
/// ретраями предбуферизации и защищённой `Range`-докачкой в фоне.
pub async fn stream_track_resilient(
    http: Client,
    urls: Vec<String>,
    refresh_urls: Option<RefreshUrlsFn>,
    track_id: String,
) -> Result<StreamReader> {
    const MAX_INIT_RETRIES: u8 = 5;

    let mut pool = UrlPool::new(urls, refresh_urls);
    anyhow::ensure!(pool.current().is_some(), "нет ссылки на аудиопоток");

    let mut initial = Vec::with_capacity(PREBUFFER_BYTES * 2);
    let mut total_len: Option<u64> = None;
    let mut init_retries = 0u8;
    let mut eof_reached;

    let resp = loop {
        let Some(cur_url) = pool.current().map(str::to_string) else {
            anyhow::bail!("нет доступных зеркал аудиопотока");
        };

        let mut req = http.get(&cur_url);
        if !initial.is_empty() {
            req = req.header(reqwest::header::RANGE, format!("bytes={}-", initial.len()));
        }

        let send_res = tokio::time::timeout(CONNECT_TIMEOUT, req.send()).await;
        let mut candidate = match send_res {
            Ok(Ok(r)) => {
                let status = r.status();
                let code = status.as_u16();
                if !initial.is_empty() && status == reqwest::StatusCode::PARTIAL_CONTENT {
                    if let Some(updated_total) =
                        validate_partial_response(&r, initial.len() as u64, total_len)
                    {
                        total_len = updated_total;
                        r
                    } else {
                        initial.clear();
                        total_len = None;
                        if init_retries >= MAX_INIT_RETRIES {
                            anyhow::bail!("несовпадение диапазона при старте аудиопотока");
                        }
                        init_retries += 1;
                        let delay = pool.advance(false).await;
                        tokio::time::sleep(delay).await;
                        continue;
                    }
                } else if status == reqwest::StatusCode::OK {
                    initial.clear();
                    total_len = r.content_length();
                    r
                } else {
                    let auth_exp = is_auth_expired_status(code);
                    if (!is_retryable_http_status(code)
                        && pool.urls.len() <= 1
                        && pool.refresh.is_none())
                        || init_retries >= MAX_INIT_RETRIES
                    {
                        anyhow::bail!("сервер вернул ошибку HTTP {code} при загрузке аудио");
                    }
                    init_retries += 1;
                    let delay = pool.advance(auth_exp).await;
                    tokio::time::sleep(delay).await;
                    continue;
                }
            }
            Ok(Err(e)) => {
                if e.is_connect() {
                    crate::dns::invalidate_network_cache();
                }
                if init_retries >= MAX_INIT_RETRIES {
                    return Err(e).context("ошибка соединения при загрузке аудио");
                }
                init_retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
            Err(_) => {
                crate::dns::invalidate_network_cache();
                if init_retries >= MAX_INIT_RETRIES {
                    anyhow::bail!("превышено время ожидания ответа CDN при старте трека");
                }
                init_retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
        };

        eof_reached = false;
        let mut prebuf_err: Option<anyhow::Error> = None;
        while initial.len() < PREBUFFER_BYTES {
            match tokio::time::timeout(CHUNK_STALL_TIMEOUT, candidate.chunk()).await {
                Ok(Ok(Some(chunk))) => initial.extend_from_slice(&chunk),
                Ok(Ok(None)) => {
                    eof_reached = true;
                    break;
                }
                Ok(Err(e)) => {
                    prebuf_err = Some(e.into());
                    break;
                }
                Err(_) => {
                    prebuf_err = Some(anyhow::anyhow!("таймаут предбуферизации аудиопотока"));
                    break;
                }
            }
        }

        let truncated_eof = eof_reached
            && (initial.len() <= 1024 || total_len.is_some_and(|len| (initial.len() as u64) < len));
        if prebuf_err.is_none() && !truncated_eof {
            break candidate;
        }

        if init_retries >= MAX_INIT_RETRIES {
            if let Some(err) = prebuf_err {
                return Err(err).context("ошибка предбуферизации аудиопотока");
            }
            anyhow::bail!("сервер оборвал аудиопоток на этапе предбуферизации");
        }
        init_retries += 1;
        let delay = pool.advance(false).await;
        tokio::time::sleep(delay).await;
    };

    let is_complete = (eof_reached && total_len.is_none_or(|len| initial.len() as u64 == len))
        || total_len.is_some_and(|len| initial.len() as u64 == len);
    if is_complete && initial.len() > 1024 {
        save_track(&track_id, &initial);
    }

    let shared = Arc::new(SharedStream {
        state: Mutex::new(StreamState {
            buf: initial,
            total_len,
            done: is_complete,
            error: None,
            cancelled: false,
        }),
        cvar: Condvar::new(),
    });

    if !is_complete {
        spawn_stream_background(
            &tokio::runtime::Handle::current(),
            http,
            pool,
            shared.clone(),
            track_id,
            Some(resp),
        );
    }

    Ok(StreamReader { shared, pos: 0 })
}

fn accept_continuation_response(
    r: reqwest::Response,
    offset: u64,
    expected_now: Option<u64>,
    shared_bg: &Arc<SharedStream>,
) -> Result<(reqwest::Response, u64), bool> {
    let status = r.status();
    let code = status.as_u16();
    if status == reqwest::StatusCode::PARTIAL_CONTENT {
        if let Some(updated_total) = validate_partial_response(&r, offset, expected_now) {
            if updated_total.is_some() {
                shared_bg.state.lock().total_len = updated_total;
            }
            return Ok((r, 0));
        }
        return Err(false);
    }
    if status == reqwest::StatusCode::OK {
        let len = r.content_length();
        if let Some(cl) = len
            && (cl < offset || expected_now.is_some_and(|exp| exp != cl))
        {
            return Err(false);
        }
        if expected_now.is_none() && len.is_some() {
            shared_bg.state.lock().total_len = len;
        }
        return Ok((r, offset));
    }
    Err(is_auth_expired_status(code))
}

fn spawn_stream_background(
    rt: &tokio::runtime::Handle,
    http_bg: Client,
    mut pool: UrlPool,
    shared_bg: Arc<SharedStream>,
    track_id: String,
    mut current_resp: Option<reqwest::Response>,
) {
    const MAX_BG_CONSECUTIVE_RETRIES: u8 = 6;
    const MAX_BG_TOTAL_RETRIES: u8 = 20;

    // Подготавливаем временный файл для постепенной записи трека на диск без дублирования буфера в RAM
    let mut disk_cache_file = track_path(&track_id).and_then(|path| {
        let dir = path.parent()?;
        fs::create_dir_all(dir).ok()?;
        static SEQ: AtomicU64 = AtomicU64::new(0);
        let tmp = path.with_extension(format!(
            "{}-{}.part",
            std::process::id(),
            SEQ.fetch_add(1, Ordering::Relaxed)
        ));
        let mut f = File::create(&tmp).ok()?;
        let st = shared_bg.state.lock();
        if !st.buf.is_empty() && f.write_all(&st.buf).is_err() {
            drop(f);
            let _ = fs::remove_file(&tmp);
            return None;
        }
        Some((tmp, path, f))
    });

    let cleanup_tmp = |disk_cache_file: &mut Option<(PathBuf, PathBuf, File)>| {
        if let Some((tmp, _, f)) = disk_cache_file.take() {
            drop(f);
            let _ = fs::remove_file(&tmp);
        }
    };

    rt.spawn(async move {
        let mut consecutive_retries: u8 = 0;
        let mut total_retries: u8 = 0;
        let mut bytes_this_leg: u64 = 0;
        let mut skip_prefix: u64 = 0;

        loop {
            let resume_from: Option<(u64, String, bool)> = if let Some(ref mut resp) = current_resp
            {
                match tokio::time::timeout(CHUNK_STALL_TIMEOUT, resp.chunk()).await {
                    Ok(Ok(Some(chunk))) => {
                        let mut slice: &[u8] = &chunk;
                        if skip_prefix > 0 {
                            let n = slice.len() as u64;
                            if n <= skip_prefix {
                                skip_prefix -= n;
                                continue;
                            }
                            slice = &slice[skip_prefix as usize..];
                            skip_prefix = 0;
                        }
                        let mut st = shared_bg.state.lock();
                        if st.cancelled {
                            cleanup_tmp(&mut disk_cache_file);
                            break;
                        }
                        bytes_this_leg += slice.len() as u64;
                        if bytes_this_leg >= 32 * 1024 {
                            consecutive_retries = 0;
                        }
                        st.buf.extend_from_slice(slice);
                        shared_bg.cvar.notify_all();
                        drop(st);
                        if let Some((ref tmp, _, ref mut f)) = disk_cache_file
                            && f.write_all(slice).is_err()
                        {
                            let broken_tmp = tmp.clone();
                            disk_cache_file = None;
                            let _ = fs::remove_file(broken_tmp);
                        }
                        None
                    }
                    Ok(Ok(None)) => {
                        let (downloaded, expected, cancelled) = {
                            let st = shared_bg.state.lock();
                            (st.buf.len() as u64, st.total_len, st.cancelled)
                        };
                        if cancelled {
                            cleanup_tmp(&mut disk_cache_file);
                            break;
                        }
                        // Никогда не сохраняем оборванный или подозрительно пустой поток в постоянный кэш!
                        if skip_prefix > 0
                            || expected.is_some_and(|len| downloaded < len)
                            || downloaded <= 1024
                        {
                            Some((
                                downloaded,
                                format!("преждевременный обрыв потока на {downloaded} байт"),
                                false,
                            ))
                        } else {
                            {
                                let mut st = shared_bg.state.lock();
                                st.done = true;
                                st.total_len = Some(downloaded);
                            }
                            shared_bg.cvar.notify_all();
                            if let Some((tmp, path, mut f)) = disk_cache_file.take() {
                                let synced = f.flush().is_ok() && f.sync_data().is_ok();
                                drop(f);
                                if synced && fs::rename(&tmp, &path).is_ok() {
                                    if let Some(dir) = path.parent() {
                                        trim_cache(dir);
                                    }
                                } else {
                                    let _ = fs::remove_file(&tmp);
                                }
                            }
                            break;
                        }
                    }
                    Ok(Err(e)) => {
                        let (downloaded, cancelled) = {
                            let st = shared_bg.state.lock();
                            (st.buf.len() as u64, st.cancelled)
                        };
                        if cancelled {
                            cleanup_tmp(&mut disk_cache_file);
                            break;
                        }
                        Some((downloaded, e.to_string(), false))
                    }
                    Err(_) => {
                        let (downloaded, cancelled) = {
                            let st = shared_bg.state.lock();
                            (st.buf.len() as u64, st.cancelled)
                        };
                        if cancelled {
                            cleanup_tmp(&mut disk_cache_file);
                            break;
                        }
                        Some((downloaded, "таймаут чтения аудиопотока".to_string(), false))
                    }
                }
            } else {
                // Первичная докачка хвоста после предзагруженного заголовка: 0 мс задержки на первом запросе.
                let (offset, expected_now, cancelled) = {
                    let st = shared_bg.state.lock();
                    (st.buf.len() as u64, st.total_len, st.cancelled)
                };
                if cancelled {
                    cleanup_tmp(&mut disk_cache_file);
                    break;
                }
                if expected_now.is_some_and(|len| offset >= len) {
                    {
                        let mut st = shared_bg.state.lock();
                        st.done = true;
                        st.total_len = Some(offset);
                    }
                    shared_bg.cvar.notify_all();
                    if let Some((tmp, path, mut f)) = disk_cache_file.take() {
                        let synced = f.flush().is_ok() && f.sync_data().is_ok();
                        drop(f);
                        if synced && fs::rename(&tmp, &path).is_ok() {
                            if let Some(dir) = path.parent() {
                                trim_cache(dir);
                            }
                        } else {
                            let _ = fs::remove_file(&tmp);
                        }
                    }
                    break;
                }

                let immediate_err = if let Some(cur_url) = pool.current().map(str::to_string) {
                    let send_res = tokio::time::timeout(
                        CONNECT_TIMEOUT,
                        http_bg
                            .get(&cur_url)
                            .header(reqwest::header::RANGE, format!("bytes={offset}-"))
                            .send(),
                    )
                    .await;
                    match send_res {
                        Ok(Ok(r)) => {
                            match accept_continuation_response(r, offset, expected_now, &shared_bg)
                            {
                                Ok((accepted, skip)) => {
                                    current_resp = Some(accepted);
                                    skip_prefix = skip;
                                    bytes_this_leg = 0;
                                    continue;
                                }
                                Err(auth_exp) => Some((
                                    "некорректный ответ при докачке аудиопотока".to_string(),
                                    auth_exp,
                                )),
                            }
                        }
                        Ok(Err(e)) => {
                            if e.is_connect() {
                                crate::dns::invalidate_network_cache();
                            }
                            Some((e.to_string(), false))
                        }
                        Err(_) => {
                            crate::dns::invalidate_network_cache();
                            Some((
                                "таймаут подключения при докачке аудиопотока".to_string(),
                                false,
                            ))
                        }
                    }
                } else {
                    Some(("нет доступных зеркал аудиопотока".to_string(), false))
                };
                immediate_err.map(|(reason, auth_exp)| (offset, reason, auth_exp))
            };

            if let Some((offset, reason, mut last_auth_expired)) = resume_from {
                let _ = current_resp.take();
                let mut resumed: Option<(reqwest::Response, u64)> = None;
                while consecutive_retries < MAX_BG_CONSECUTIVE_RETRIES
                    && total_retries < MAX_BG_TOTAL_RETRIES
                {
                    consecutive_retries += 1;
                    total_retries += 1;
                    let delay = pool.advance(last_auth_expired).await;
                    tokio::time::sleep(delay).await;
                    if shared_bg.state.lock().cancelled {
                        break;
                    }
                    let Some(cur_url) = pool.current().map(str::to_string) else {
                        break;
                    };
                    let send_res = tokio::time::timeout(
                        CONNECT_TIMEOUT,
                        http_bg
                            .get(&cur_url)
                            .header(reqwest::header::RANGE, format!("bytes={offset}-"))
                            .send(),
                    )
                    .await;
                    match send_res {
                        Ok(Ok(r)) => {
                            let expected_now = shared_bg.state.lock().total_len;
                            match accept_continuation_response(r, offset, expected_now, &shared_bg)
                            {
                                Ok(pair) => {
                                    resumed = Some(pair);
                                    break;
                                }
                                Err(auth_exp) => {
                                    last_auth_expired = auth_exp;
                                }
                            }
                        }
                        Ok(Err(e)) => {
                            if e.is_connect() {
                                crate::dns::invalidate_network_cache();
                            }
                            last_auth_expired = false;
                        }
                        Err(_) => {
                            crate::dns::invalidate_network_cache();
                            last_auth_expired = false;
                        }
                    }
                }
                if let Some((new_resp, new_skip)) = resumed {
                    current_resp = Some(new_resp);
                    skip_prefix = new_skip;
                    bytes_this_leg = 0;
                    continue;
                }
                {
                    let mut st = shared_bg.state.lock();
                    if !st.cancelled {
                        st.error = Some(reason);
                    }
                    st.done = true;
                }
                shared_bg.cvar.notify_all();
                cleanup_tmp(&mut disk_cache_file);
                break;
            }
        }
    });
}

/// Предзагружает в память первые `HEAD_PREFETCH_BYTES` трека через `Range: bytes=0-65535`.
pub async fn prefetch_track_head(
    http: &Client,
    urls: Vec<String>,
    refresh_urls: Option<RefreshUrlsFn>,
) -> Result<PrefetchedHead> {
    const MAX_RETRIES: u8 = 2;
    let mut pool = UrlPool::new(urls, refresh_urls);
    anyhow::ensure!(
        pool.current().is_some(),
        "нет ссылки для предзагрузки трека"
    );

    let mut retries = 0u8;
    loop {
        let Some(cur_url) = pool.current().map(str::to_string) else {
            anyhow::bail!("нет доступных зеркал для предзагрузки");
        };
        let req = http.get(&cur_url).header(
            reqwest::header::RANGE,
            format!("bytes=0-{}", HEAD_PREFETCH_BYTES - 1),
        );
        let send_res = tokio::time::timeout(CONNECT_TIMEOUT, req.send()).await;
        let (mut resp, total_len, is_partial) = match send_res {
            Ok(Ok(r)) => {
                let status = r.status();
                let code = status.as_u16();
                if status == reqwest::StatusCode::PARTIAL_CONTENT {
                    if let Some(total) = validate_partial_response(&r, 0, None) {
                        (r, total, true)
                    } else if retries < MAX_RETRIES {
                        retries += 1;
                        let delay = pool.advance(false).await;
                        tokio::time::sleep(delay).await;
                        continue;
                    } else {
                        anyhow::bail!("некорректный ответ Range при предзагрузке");
                    }
                } else if status == reqwest::StatusCode::OK {
                    let total = r.content_length();
                    (r, total, false)
                } else {
                    let auth_exp = is_auth_expired_status(code);
                    if (!is_retryable_http_status(code)
                        && pool.urls.len() <= 1
                        && pool.refresh.is_none())
                        || retries >= MAX_RETRIES
                    {
                        anyhow::bail!("HTTP {code} при предзагрузке трека");
                    }
                    retries += 1;
                    let delay = pool.advance(auth_exp).await;
                    tokio::time::sleep(delay).await;
                    continue;
                }
            }
            Ok(Err(e)) => {
                if e.is_connect() {
                    crate::dns::invalidate_network_cache();
                }
                if retries >= MAX_RETRIES {
                    return Err(e.into());
                }
                retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
            Err(_) => {
                crate::dns::invalidate_network_cache();
                if retries >= MAX_RETRIES {
                    anyhow::bail!("таймаут подключения при предзагрузке трека");
                }
                retries += 1;
                let delay = pool.advance(false).await;
                tokio::time::sleep(delay).await;
                continue;
            }
        };

        let mut bytes = Vec::with_capacity(HEAD_PREFETCH_BYTES);
        let mut eof_reached = false;
        let mut read_err: Option<anyhow::Error> = None;
        while bytes.len() < HEAD_PREFETCH_BYTES {
            match tokio::time::timeout(CHUNK_STALL_TIMEOUT, resp.chunk()).await {
                Ok(Ok(Some(chunk))) => {
                    bytes.extend_from_slice(&chunk);
                    if !is_partial && bytes.len() >= HEAD_PREFETCH_BYTES {
                        break;
                    }
                }
                Ok(Ok(None)) => {
                    eof_reached = true;
                    break;
                }
                Ok(Err(e)) => {
                    read_err = Some(e.into());
                    break;
                }
                Err(_) => {
                    read_err = Some(anyhow::anyhow!("таймаут чтения при предзагрузке"));
                    break;
                }
            }
        }
        drop(resp);

        let is_complete = if is_partial {
            total_len.is_some_and(|t| bytes.len() as u64 >= t)
        } else {
            (eof_reached && total_len.is_none_or(|t| bytes.len() as u64 == t))
                || total_len.is_some_and(|t| bytes.len() as u64 == t)
        };

        if read_err.is_none() && bytes.len() > 1024 {
            return Ok(PrefetchedHead {
                bytes,
                total_len,
                is_complete,
            });
        }
        if retries >= MAX_RETRIES {
            if let Some(err) = read_err {
                return Err(err);
            }
            anyhow::bail!("пустой ответ при предзагрузке трека");
        }
        retries += 1;
        let delay = pool.advance(false).await;
        tokio::time::sleep(delay).await;
    }
}

/// Синхронно создаёт `StreamReader` из предзагруженного заголовка и сразу запускает фоновую докачку хвоста.
pub fn stream_track_from_head(
    rt: &tokio::runtime::Handle,
    http: Client,
    urls: Vec<String>,
    refresh_urls: Option<RefreshUrlsFn>,
    track_id: String,
    head: PrefetchedHead,
) -> StreamReader {
    let is_complete = head.is_complete;
    if is_complete && head.bytes.len() > 1024 {
        save_track(&track_id, &head.bytes);
    }
    let total_len = head
        .total_len
        .or(is_complete.then_some(head.bytes.len() as u64));
    let shared = Arc::new(SharedStream {
        state: Mutex::new(StreamState {
            buf: head.bytes,
            total_len,
            done: is_complete,
            error: None,
            cancelled: false,
        }),
        cvar: Condvar::new(),
    });
    if !is_complete {
        spawn_stream_background(
            rt,
            http,
            UrlPool::new(urls, refresh_urls),
            shared.clone(),
            track_id,
            None,
        );
    }
    StreamReader { shared, pos: 0 }
}
