use std::collections::VecDeque;
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use futures_util::{SinkExt, StreamExt};
use parking_lot::Mutex;
use serde::{Deserialize, Deserializer, Serialize, Serializer};
use tokio::runtime::Handle;
use tokio::sync::mpsc;
use tokio_tungstenite::connect_async;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::client::IntoClientRequest;
use tokio_tungstenite::tungstenite::http::HeaderValue;

use crate::config;
use crate::core::{EVENT_FEATURE, EventSink};

const REDIRECT_URL: &str =
    "wss://ynison.music.yandex.ru/redirector.YnisonRedirectService/GetRedirectToYnison";
const ORIGIN_HEADER: &str = "https://music.yandex.ru";
const DEFAULT_KEEP_ALIVE_SECS: u64 = 25;
const WATERMARK_TTL: Duration = Duration::from_secs(5);
const WATERMARK_MAX: usize = 16;
const DISCONNECT_SENTINEL_DEVICE_ID: &str = "server-paused-on-active-device-disconnecting";
const MAX_SYNC_QUEUE_WINDOW: usize = 100;
// Шаг кнопок на пульте — 10 %. Ползунок по-прежнему принимает любые значения.
const REMOTE_VOLUME_STEPS: i32 = 10;

mod proto_i64 {
    use super::*;
    use serde::de::{self, Visitor};

    pub fn serialize<S: Serializer>(val: &i64, s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&val.to_string())
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<i64, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = i64;
            fn expecting(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
                f.write_str("int64 as string, number, or null")
            }
            fn visit_i64<E: de::Error>(self, v: i64) -> Result<i64, E> {
                Ok(v)
            }
            fn visit_u64<E: de::Error>(self, v: u64) -> Result<i64, E> {
                i64::try_from(v).map_err(|_| E::custom("u64 overflow"))
            }
            fn visit_f64<E: de::Error>(self, v: f64) -> Result<i64, E> {
                Ok(v as i64)
            }
            fn visit_str<E: de::Error>(self, v: &str) -> Result<i64, E> {
                if v.trim().is_empty() {
                    return Ok(0);
                }
                v.trim()
                    .parse::<i64>()
                    .map_err(|e| E::custom(format!("invalid int64 '{v}': {e}")))
            }
            fn visit_unit<E: de::Error>(self) -> Result<i64, E> {
                Ok(0)
            }
            fn visit_none<E: de::Error>(self) -> Result<i64, E> {
                Ok(0)
            }
        }
        d.deserialize_any(V)
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct KeepAliveParams {
    #[serde(default)]
    pub keep_alive_time_seconds: Option<u64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct RedirectResponse {
    #[serde(default)]
    pub host: String,
    #[serde(default)]
    pub redirect_ticket: String,
    #[serde(default, with = "proto_i64")]
    pub session_id: i64,
    #[serde(default)]
    pub keep_alive_params: Option<KeepAliveParams>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct UpdateVersion {
    #[serde(default)]
    pub device_id: String,
    #[serde(default, with = "proto_i64")]
    pub version: i64,
    #[serde(default, with = "proto_i64")]
    pub timestamp_ms: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeviceInfo {
    #[serde(default)]
    pub device_id: String,
    #[serde(default)]
    pub title: String,
    #[serde(default, rename = "type")]
    pub device_type: String,
    #[serde(default)]
    pub app_name: String,
    #[serde(default)]
    pub app_version: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeviceCapabilities {
    #[serde(default)]
    pub can_be_player: bool,
    #[serde(default)]
    pub can_be_remote_controller: bool,
    #[serde(default)]
    pub volume_granularity: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeviceVolume {
    #[serde(default)]
    pub volume: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub version: Option<UpdateVersion>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Device {
    #[serde(default)]
    pub info: Option<DeviceInfo>,
    #[serde(default)]
    pub volume: f64,
    #[serde(default)]
    pub capabilities: Option<DeviceCapabilities>,
    #[serde(default)]
    pub is_offline: bool,
    #[serde(default)]
    pub volume_info: Option<DeviceVolume>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlayingStatus {
    #[serde(default, with = "proto_i64")]
    pub progress_ms: i64,
    #[serde(default, with = "proto_i64")]
    pub duration_ms: i64,
    #[serde(default)]
    pub paused: bool,
    #[serde(default = "default_speed")]
    pub playback_speed: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub version: Option<UpdateVersion>,
}

fn default_speed() -> f64 {
    1.0
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlayerStateOptions {
    #[serde(default)]
    pub repeat_mode: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Shuffle {
    #[serde(default)]
    pub playable_indices: Vec<i32>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Playable {
    #[serde(default)]
    pub playable_id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub album_id_optional: Option<String>,
    #[serde(default)]
    pub playable_type: String,
    #[serde(default)]
    pub from: String,
    #[serde(default)]
    pub title: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cover_url_optional: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlayerQueue {
    #[serde(default)]
    pub current_playable_index: i32,
    #[serde(default)]
    pub entity_id: String,
    #[serde(default)]
    pub entity_type: String,
    #[serde(default)]
    pub playable_list: Vec<Playable>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub options: Option<PlayerStateOptions>,
    #[serde(default)]
    pub entity_context: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shuffle_optional: Option<Shuffle>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub version: Option<UpdateVersion>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlayerState {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub status: Option<PlayingStatus>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub player_queue: Option<PlayerQueue>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct PutYnisonStateResponse {
    #[serde(default)]
    pub player_state: Option<PlayerState>,
    #[serde(default)]
    pub active_device_id_optional: Option<String>,
    #[serde(default)]
    pub devices: Vec<Device>,
    #[serde(default, with = "proto_i64")]
    pub timestamp_ms: i64,
    #[serde(default)]
    pub rid: String,
}

#[derive(Debug, Clone, Serialize, Default)]
pub struct UpdateFullState {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub player_state: Option<PlayerState>,
    pub is_currently_active: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub device: Option<UpdateDevice>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdateDevice {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub info: Option<DeviceInfo>,
    pub volume: f64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub capabilities: Option<DeviceCapabilities>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volume_info: Option<DeviceVolume>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdateActiveDevice {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub device_id_optional: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdatePlayingStatus {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub playing_status: Option<PlayingStatus>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdatePlayerState {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub player_state: Option<PlayerState>,
}

#[derive(Debug, Clone, Serialize)]
pub struct UpdateVolumeInfo {
    pub device_id: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volume_info: Option<DeviceVolume>,
}

#[derive(Debug, Clone, Serialize, Default)]
pub struct PutYnisonStateRequest {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update_full_state: Option<UpdateFullState>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update_active_device: Option<UpdateActiveDevice>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update_playing_status: Option<UpdatePlayingStatus>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update_player_state: Option<UpdatePlayerState>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update_volume_info: Option<UpdateVolumeInfo>,
    #[serde(with = "proto_i64")]
    pub player_action_timestamp_ms: i64,
    pub rid: String,
    pub activity_interception_type: &'static str,
}

#[derive(Debug, Clone)]
pub enum YnisonAction {
    SyncQueueAndPlay {
        track_ids: Vec<String>,
        current_index: usize,
        progress_ms: i64,
        paused: bool,
        repeat_mode: u8,
        shuffle: bool,
    },
    SetPaused(bool),
    SeekMs(i64),
    SetVolume(f32),
    BecameInactive,
}

#[derive(Debug, Clone)]
pub struct LocalTrackMeta {
    pub id: String,
    pub album_id: Option<String>,
    pub title: String,
    pub cover_uri: Option<String>,
}

#[derive(Debug, Clone)]
pub struct LocalPlaybackSnapshot {
    pub tracks: Vec<LocalTrackMeta>,
    pub current_index: Option<usize>,
    pub progress_ms: i64,
    pub duration_ms: i64,
    pub paused: bool,
    pub playback_speed: f64,
    pub volume: f32,
    pub repeat_mode: u8,
    pub shuffle: bool,
    pub intercept: bool,
}

#[derive(Debug, Clone)]
struct OutboundWatermark {
    track_id: String,
    progress_ms: i64,
    paused: bool,
    sent_at: Instant,
}

#[derive(Debug, Clone, Default)]
struct WatermarkTracker {
    entries: VecDeque<OutboundWatermark>,
}

impl WatermarkTracker {
    fn record(&mut self, track_id: String, progress_ms: i64, paused: bool) {
        self.prune();
        if self.entries.len() >= WATERMARK_MAX {
            self.entries.pop_front();
        }
        self.entries.push_back(OutboundWatermark {
            track_id,
            progress_ms,
            paused,
            sent_at: Instant::now(),
        });
    }

    fn prune(&mut self) {
        while let Some(front) = self.entries.front() {
            if front.sent_at.elapsed() > WATERMARK_TTL {
                self.entries.pop_front();
            } else {
                break;
            }
        }
    }

    fn matches_echo(&mut self, track_id: &str, progress_ms: i64, paused: bool) -> bool {
        self.prune();
        self.entries.iter().any(|e| {
            e.track_id == track_id
                && e.paused == paused
                && (e.progress_ms - progress_ms).abs() <= 2500
        })
    }
}

#[derive(Debug, Clone)]
struct ServerErrorInfo {
    message: String,
    unauthorized: bool,
    displaced: bool,
    go_away_secs: Option<u64>,
    backoff_ms: Vec<u64>,
}

fn parse_server_error(frame: &str) -> Option<ServerErrorInfo> {
    if !frame.contains("\"error\"") {
        return None;
    }
    let val: serde_json::Value = serde_json::from_str(frame).ok()?;
    let err = val.get("error")?.as_object()?;
    let message = err
        .get("message")
        .and_then(|v| v.as_str())
        .unwrap_or("Ошибка Ynison")
        .to_string();
    let grpc_code = err.get("grpc_code").and_then(|v| v.as_i64()).unwrap_or(0);
    let http_code = err.get("http_code").and_then(|v| v.as_i64()).unwrap_or(0);
    let details = err
        .get("details")
        .or_else(|| err.get("extra_headers"))
        .and_then(|v| v.as_object());
    let error_code = details
        .and_then(|d| d.get("ynison-error-code"))
        .and_then(|v| {
            v.as_str()
                .map(str::to_string)
                .or_else(|| v.as_i64().map(|n| n.to_string()))
        });
    let go_away_secs = details
        .and_then(|d| d.get("ynison-go-away-for-seconds"))
        .and_then(|v| {
            v.as_u64()
                .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
        });
    let backoff_ms = details
        .and_then(|d| d.get("ynison-backoff-millis"))
        .and_then(|v| v.as_str())
        .map(|s| {
            s.split(':')
                .filter_map(|part| part.trim().parse::<u64>().ok())
                .collect::<Vec<_>>()
        })
        .unwrap_or_default();

    let unauthorized = matches!(grpc_code, 7 | 16) || matches!(http_code, 401 | 403);
    let displaced = error_code.as_deref() == Some("400090001");

    Some(ServerErrorInfo {
        message,
        unauthorized,
        displaced,
        go_away_secs,
        backoff_ms,
    })
}

fn unix_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as i64
}

pub fn new_uuid_v4() -> String {
    let a = rand_u64();
    let b = rand_u64();
    format!(
        "{:08x}-{:04x}-4{:03x}-{:04x}-{:012x}",
        (a >> 32) as u32,
        ((a >> 16) & 0xffff) as u16,
        (a & 0x0fff) as u16,
        0x8000 | ((b >> 48) & 0x3fff) as u16,
        b & 0xffff_ffff_ffff
    )
}

fn new_rid() -> String {
    new_uuid_v4()
}

fn rand_u64() -> u64 {
    use std::collections::hash_map::RandomState;
    use std::hash::{BuildHasher, Hasher};
    let mut h = RandomState::new().build_hasher();
    h.write_u64(unix_ms() as u64);
    h.finish()
}

pub fn generate_device_id() -> String {
    format!("{:016x}", rand_u64())
}

fn new_version(device_id: &str) -> UpdateVersion {
    let v = (rand_u64() & 0x0fff_ffff_ffff_ffff) as i64;
    UpdateVersion {
        device_id: device_id.to_string(),
        version: v.max(1),
        timestamp_ms: unix_ms(),
    }
}

fn zero_version(device_id: &str) -> UpdateVersion {
    UpdateVersion {
        device_id: device_id.to_string(),
        version: 0,
        timestamp_ms: 0,
    }
}

pub fn repeat_mode_to_str(mode: u8) -> &'static str {
    match mode {
        1 => "ALL",
        2 => "ONE",
        _ => "NONE",
    }
}

pub fn repeat_mode_from_str(s: &str) -> u8 {
    match s.to_ascii_uppercase().as_str() {
        "ALL" => 1,
        "ONE" => 2,
        _ => 0,
    }
}

pub fn playback_order(queue: &PlayerQueue) -> Vec<usize> {
    let total = queue.playable_list.len();
    if total == 0 {
        return Vec::new();
    }
    if let Some(shuf) = &queue.shuffle_optional
        && shuf.playable_indices.len() == total
    {
        let mut seen = vec![false; total];
        let mut valid = true;
        let mut order = Vec::with_capacity(total);
        for &idx in &shuf.playable_indices {
            if let Ok(u) = usize::try_from(idx)
                && u < total
                && !seen[u]
            {
                seen[u] = true;
                order.push(u);
            } else {
                valid = false;
                break;
            }
        }
        if valid {
            return order;
        }
    }
    (0..total).collect()
}

pub fn neighbour_index(queue: &PlayerQueue, delta: i32) -> Option<usize> {
    let order = playback_order(queue);
    if order.is_empty() {
        return None;
    }
    let cur = usize::try_from(queue.current_playable_index).ok()?;
    let pos = order.iter().position(|&idx| idx == cur)? as isize;
    let mut target = pos + delta as isize;
    let repeat_all = queue
        .options
        .as_ref()
        .is_some_and(|o| o.repeat_mode.eq_ignore_ascii_case("ALL"));
    let len = order.len() as isize;
    if repeat_all {
        target = ((target % len) + len) % len;
    }
    if target >= 0 && target < len {
        Some(order[target as usize])
    } else {
        None
    }
}

fn pct_encode_subprotocol(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len() + 32);
    for b in raw.as_bytes() {
        let unreserved =
            matches!(b, b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~');
        if unreserved {
            out.push(*b as char);
        } else {
            out.push('%');
            out.push_str(&format!("{b:02X}"));
        }
    }
    out
}

fn json_escape_str(s: &str) -> String {
    serde_json::to_string(s).unwrap_or_else(|_| "\"\"".to_string())
}

fn build_subprotocol_header(
    device_id: &str,
    device_name: &str,
    ticket: Option<&str>,
    session_id: Option<i64>,
) -> String {
    let inner_info = serde_json::json!({
        "app_name": "ymusic",
        "title": device_name,
        "type": 9,
    })
    .to_string();
    let mut desc = format!(
        "{{\"Ynison-Device-Id\":{},\"Ynison-Device-Info\":{}",
        json_escape_str(device_id),
        json_escape_str(&inner_info)
    );
    if let Some(t) = ticket {
        desc.push_str(",\"Ynison-Redirect-Ticket\":");
        desc.push_str(&json_escape_str(t));
    }
    if let Some(sid) = session_id {
        desc.push_str(",\"Ynison-Session-Id\":");
        desc.push_str(&json_escape_str(&sid.to_string()));
    }
    desc.push('}');
    format!("Bearer, v2, {}", pct_encode_subprotocol(&desc))
}

fn build_ws_request(
    url: &str,
    token: &str,
    device_id: &str,
    device_name: &str,
    ticket: Option<&str>,
    session_id: Option<i64>,
) -> anyhow::Result<tokio_tungstenite::tungstenite::handshake::client::Request> {
    let mut req = url.into_client_request()?;
    let proto = build_subprotocol_header(device_id, device_name, ticket, session_id);
    let headers = req.headers_mut();
    headers.insert("Origin", HeaderValue::from_static(ORIGIN_HEADER));
    headers.insert(
        "Authorization",
        HeaderValue::from_str(&format!("OAuth {token}"))?,
    );
    headers.insert("Sec-WebSocket-Protocol", HeaderValue::from_str(&proto)?);
    headers.insert(
        "User-Agent",
        HeaderValue::from_static(concat!(
            "Mozilla/5.0 (X11; Linux x86_64) ymusic/",
            env!("CARGO_PKG_VERSION")
        )),
    );
    Ok(req)
}

fn cover_from_uri(uri: &str) -> String {
    let trimmed = uri.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    if trimmed.starts_with("http://") || trimmed.starts_with("https://") {
        trimmed.replace("%%", "200x200")
    } else {
        format!("https://{}", trimmed.replace("%%", "200x200"))
    }
}

fn windowed_queue(snap: &LocalPlaybackSnapshot) -> (Vec<Playable>, i32) {
    if snap.tracks.is_empty() {
        return (Vec::new(), -1);
    }
    let cur = snap.current_index.unwrap_or(0).min(snap.tracks.len() - 1);
    let total = snap.tracks.len();
    let (start, end) = if total <= MAX_SYNC_QUEUE_WINDOW {
        (0, total)
    } else {
        let half = MAX_SYNC_QUEUE_WINDOW / 2;
        let mut s = cur.saturating_sub(half);
        let mut e = s + MAX_SYNC_QUEUE_WINDOW;
        if e > total {
            e = total;
            s = e.saturating_sub(MAX_SYNC_QUEUE_WINDOW);
        }
        (s, e)
    };
    let list = snap.tracks[start..end]
        .iter()
        .map(|t| Playable {
            playable_id: t.id.clone(),
            album_id_optional: t.album_id.clone(),
            playable_type: "TRACK".to_string(),
            from: "ymusic".to_string(),
            title: t.title.clone(),
            cover_url_optional: t.cover_uri.clone(),
        })
        .collect();
    let idx = if snap.current_index.is_some() {
        (cur - start) as i32
    } else {
        -1
    };
    (list, idx)
}

fn build_player_state_from_snapshot(device_id: &str, snap: &LocalPlaybackSnapshot) -> PlayerState {
    let (playable_list, current_idx) = windowed_queue(snap);
    let shuffle_optional = if snap.shuffle && !playable_list.is_empty() {
        Some(Shuffle {
            playable_indices: (0..playable_list.len() as i32).collect(),
        })
    } else {
        None
    };
    PlayerState {
        status: Some(PlayingStatus {
            progress_ms: snap.progress_ms.max(0),
            duration_ms: snap.duration_ms.max(0),
            paused: snap.paused,
            playback_speed: if snap.playback_speed <= 0.0 {
                1.0
            } else {
                snap.playback_speed
            },
            version: Some(new_version(device_id)),
        }),
        player_queue: Some(PlayerQueue {
            current_playable_index: current_idx,
            entity_id: String::new(),
            entity_type: "VARIOUS".to_string(),
            playable_list,
            options: Some(PlayerStateOptions {
                repeat_mode: repeat_mode_to_str(snap.repeat_mode).to_string(),
            }),
            entity_context: "BASED_ON_ENTITY_BY_DEFAULT".to_string(),
            shuffle_optional,
            version: Some(new_version(device_id)),
        }),
    }
}

pub fn build_registration_request(
    device_id: &str,
    device_name: &str,
    volume: f64,
) -> PutYnisonStateRequest {
    PutYnisonStateRequest {
        update_full_state: Some(UpdateFullState {
            player_state: Some(PlayerState {
                status: Some(PlayingStatus {
                    progress_ms: 0,
                    duration_ms: 0,
                    paused: true,
                    playback_speed: 1.0,
                    version: Some(zero_version(device_id)),
                }),
                player_queue: Some(PlayerQueue {
                    current_playable_index: -1,
                    entity_id: String::new(),
                    entity_type: "VARIOUS".to_string(),
                    playable_list: Vec::new(),
                    options: Some(PlayerStateOptions {
                        repeat_mode: "NONE".to_string(),
                    }),
                    entity_context: "BASED_ON_ENTITY_BY_DEFAULT".to_string(),
                    shuffle_optional: None,
                    version: Some(zero_version(device_id)),
                }),
            }),
            is_currently_active: false,
            device: Some(UpdateDevice {
                info: Some(DeviceInfo {
                    device_id: device_id.to_string(),
                    title: device_name.to_string(),
                    device_type: "WEB_DESKTOP".to_string(),
                    app_name: "ymusic".to_string(),
                    app_version: env!("CARGO_PKG_VERSION").to_string(),
                }),
                volume,
                capabilities: Some(DeviceCapabilities {
                    can_be_player: true,
                    can_be_remote_controller: true,
                    volume_granularity: REMOTE_VOLUME_STEPS,
                }),
                volume_info: Some(DeviceVolume {
                    volume,
                    version: Some(zero_version(device_id)),
                }),
            }),
        }),
        player_action_timestamp_ms: 0,
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    }
}

enum WorkerMsg {
    SetToken(Option<String>),
    SetConfig {
        enabled: bool,
        device_name: String,
    },
    Reconnect,
    PushLocalState(LocalPlaybackSnapshot),
    PushLocalVolume(f32),
    PushHeartbeat {
        progress_ms: i64,
        duration_ms: i64,
        paused: bool,
        playback_speed: f64,
    },
    SelectDevice(String),
    RemoteToggle,
    RemoteNext,
    RemotePrev,
    RemoteSeek(i64),
    RemoteVolume {
        device_id: String,
        volume: f64,
    },
}

#[derive(Debug, Clone)]
struct SharedYnisonState {
    enabled: bool,
    connected: bool,
    status_text: String,
    is_error: bool,
    device_id: String,
    device_name: String,
    token: Option<String>,
    active_device_id: Option<String>,
    devices: Vec<Device>,
    latest_player_state: Option<PlayerState>,
    latest_timestamp_ms: i64,
    last_local_snapshot: Option<LocalPlaybackSnapshot>,
    last_local_volume: f64,
    watermarks: WatermarkTracker,
    last_applied_track_id: Option<String>,
    last_applied_index: Option<i32>,
    last_applied_paused: Option<bool>,
    last_applied_progress_ms: Option<i64>,
    last_applied_repeat: Option<u8>,
    last_applied_shuffle: Option<bool>,
}

impl Default for SharedYnisonState {
    fn default() -> Self {
        Self {
            enabled: true,
            connected: false,
            status_text: "Отключено".to_string(),
            is_error: false,
            device_id: String::new(),
            device_name: "ymusic".to_string(),
            token: None,
            active_device_id: None,
            devices: Vec::new(),
            latest_player_state: None,
            latest_timestamp_ms: 0,
            last_local_snapshot: None,
            last_local_volume: 0.7,
            watermarks: WatermarkTracker::default(),
            last_applied_track_id: None,
            last_applied_index: None,
            last_applied_paused: None,
            last_applied_progress_ms: None,
            last_applied_repeat: None,
            last_applied_shuffle: None,
        }
    }
}

pub struct Ynison {
    tx: Option<mpsc::UnboundedSender<WorkerMsg>>,
    shared: Arc<Mutex<SharedYnisonState>>,
    sink: Option<Arc<dyn EventSink>>,
}

impl Ynison {
    pub fn disabled() -> Self {
        Self {
            tx: None,
            shared: Arc::new(Mutex::new(SharedYnisonState {
                enabled: false,
                ..Default::default()
            })),
            sink: None,
        }
    }

    pub fn spawn_with_sink(
        rt: Handle,
        sink: Arc<dyn EventSink>,
        on_action: impl Fn(YnisonAction) + Send + Sync + 'static,
    ) -> Self {
        let shared = Arc::new(Mutex::new(SharedYnisonState::default()));
        let (tx, rx) = mpsc::unbounded_channel();
        let on_action: Arc<dyn Fn(YnisonAction) + Send + Sync> = Arc::new(on_action);
        let worker_shared = shared.clone();
        let worker_sink = sink.clone();
        let worker_tx = tx.clone();

        rt.spawn(async move {
            run_worker(worker_shared, worker_sink, on_action, worker_tx, rx).await;
        });

        Self {
            tx: Some(tx),
            shared,
            sink: Some(sink),
        }
    }

    pub fn load_initial(&self, settings: &config::UserSettings) -> String {
        let device_id = settings
            .ynison_device_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_string)
            .unwrap_or_else(generate_device_id);
        let device_name = settings
            .ynison_device_name
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("ymusic")
            .to_string();
        {
            let mut st = self.shared.lock();
            st.enabled = settings.ynison_enabled;
            st.device_id = device_id.clone();
            st.device_name = device_name;
            st.last_local_volume = f64::from(settings.volume.clamp(0.0, 1.0));
            st.status_text = if settings.ynison_enabled {
                "Ожидание входа".to_string()
            } else {
                "Отключено".to_string()
            };
        }
        self.emit_status();
        device_id
    }

    pub fn device_id(&self) -> String {
        self.shared.lock().device_id.clone()
    }

    pub fn is_self_active(&self) -> bool {
        let st = self.shared.lock();
        !st.device_id.is_empty() && st.active_device_id.as_deref() == Some(st.device_id.as_str())
    }

    pub fn set_token(&self, token: Option<String>) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::SetToken(token));
        }
    }

    pub fn set_config(&self, enabled: bool, device_name: String) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::SetConfig {
                enabled,
                device_name,
            });
        }
    }

    pub fn push_local_state(&self, snap: LocalPlaybackSnapshot) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::PushLocalState(snap));
        }
    }

    pub fn push_local_volume(&self, volume: f32) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::PushLocalVolume(volume));
        }
    }

    pub fn push_heartbeat(
        &self,
        progress_ms: i64,
        duration_ms: i64,
        paused: bool,
        playback_speed: f64,
    ) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::PushHeartbeat {
                progress_ms,
                duration_ms,
                paused,
                playback_speed,
            });
        }
    }

    pub fn select_device(&self, device_id: String) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::SelectDevice(device_id));
        }
    }

    pub fn remote_toggle(&self) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::RemoteToggle);
        }
    }

    pub fn remote_next(&self) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::RemoteNext);
        }
    }

    pub fn remote_prev(&self) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::RemotePrev);
        }
    }

    pub fn remote_seek(&self, pos_ms: i64) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::RemoteSeek(pos_ms));
        }
    }

    pub fn remote_volume(&self, device_id: String, volume: f64) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::RemoteVolume { device_id, volume });
        }
    }

    pub fn reconnect(&self) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(WorkerMsg::Reconnect);
        }
    }

    pub fn emit_status(&self) {
        let Some(sink) = &self.sink else { return };
        let payload = {
            let st = self.shared.lock();
            build_status_payload(&st)
        };
        sink.on_event(EVENT_FEATURE, &payload.to_string());
    }
}

fn build_status_payload(st: &SharedYnisonState) -> serde_json::Value {
    let self_id = st.device_id.as_str();
    let active_id = st.active_device_id.as_deref().unwrap_or("");
    let is_self_active = !self_id.is_empty() && active_id == self_id;

    let mut devices_json = Vec::with_capacity(st.devices.len());
    for d in &st.devices {
        if d.is_offline {
            continue;
        }
        let Some(info) = &d.info else { continue };
        let is_self = info.device_id == self_id;
        let is_active = !active_id.is_empty() && info.device_id == active_id;
        let vol = d
            .volume_info
            .as_ref()
            .map(|vi| vi.volume)
            .unwrap_or(d.volume)
            .clamp(0.0, 1.0);
        let caps = d.capabilities.as_ref();
        devices_json.push(serde_json::json!({
            "id": info.device_id,
            "title": if info.title.trim().is_empty() { info.app_name.clone() } else { info.title.clone() },
            "app_name": info.app_name,
            "type": info.device_type,
            "is_self": is_self,
            "is_active": is_active,
            "can_be_player": caps.is_some_and(|c| c.can_be_player),
            "volume": vol,
            "volume_granularity": caps.map_or(0, |c| c.volume_granularity),
        }));
    }

    let remote_track = if let Some(ps) = &st.latest_player_state
        && let Some(q) = &ps.player_queue
        && let Ok(idx) = usize::try_from(q.current_playable_index)
        && let Some(p) = q.playable_list.get(idx)
    {
        let status = ps.status.as_ref();
        serde_json::json!({
            "has_track": true,
            "id": p.playable_id,
            "title": p.title,
            "cover_url": p.cover_url_optional.as_deref().map(cover_from_uri).unwrap_or_default(),
            "progress_ms": status.map_or(0, |s| s.progress_ms),
            "duration_ms": status.map_or(0, |s| s.duration_ms),
            "paused": status.is_none_or(|s| s.paused),
            "playback_speed": status.map_or(1.0, |s| s.playback_speed),
            "timestamp_ms": st.latest_timestamp_ms,
        })
    } else {
        serde_json::json!({
            "has_track": false,
            "id": "",
            "title": "",
            "cover_url": "",
            "progress_ms": 0,
            "duration_ms": 0,
            "paused": true,
            "playback_speed": 1.0,
            "timestamp_ms": 0,
        })
    };

    serde_json::json!({
        "type": "ynison_status",
        "enabled": st.enabled,
        "connected": st.connected,
        "text": st.status_text,
        "is_error": st.is_error,
        "device_id": st.device_id,
        "device_name": st.device_name,
        "active_device_id": active_id,
        "is_self_active": is_self_active,
        "devices": devices_json,
        "remote_track": remote_track,
    })
}

fn emit_status_with_sink(sink: &Arc<dyn EventSink>, shared: &Arc<Mutex<SharedYnisonState>>) {
    let payload = {
        let st = shared.lock();
        build_status_payload(&st)
    };
    sink.on_event(EVENT_FEATURE, &payload.to_string());
}

async fn run_worker(
    shared: Arc<Mutex<SharedYnisonState>>,
    sink: Arc<dyn EventSink>,
    on_action: Arc<dyn Fn(YnisonAction) + Send + Sync>,
    self_tx: mpsc::UnboundedSender<WorkerMsg>,
    mut rx: mpsc::UnboundedReceiver<WorkerMsg>,
) {
    let mut attempt: u32 = 0;
    let mut server_backoff_ms: Vec<u64> = Vec::new();
    let mut forced_delay_secs: Option<u64> = None;

    loop {
        // Обработаем все накопившиеся control-сообщения, когда сокет не подключён.
        while let Ok(msg) = rx.try_recv() {
            handle_idle_msg(&shared, &sink, msg);
        }

        let (enabled, token, device_id, device_name, initial_vol) = {
            let st = shared.lock();
            (
                st.enabled,
                st.token.clone(),
                st.device_id.clone(),
                st.device_name.clone(),
                st.last_local_volume,
            )
        };

        if !enabled || token.as_deref().is_none_or(str::is_empty) {
            {
                let mut st = shared.lock();
                st.connected = false;
                st.is_error = false;
                st.active_device_id = None;
                st.devices.clear();
                st.status_text = if !enabled {
                    "Отключено".to_string()
                } else {
                    "Ожидание входа".to_string()
                };
            }
            emit_status_with_sink(&sink, &shared);
            attempt = 0;
            server_backoff_ms.clear();
            forced_delay_secs = None;

            match rx.recv().await {
                Some(msg) => {
                    handle_idle_msg(&shared, &sink, msg);
                    continue;
                }
                None => return,
            }
        }

        let token = token.unwrap();
        {
            let mut st = shared.lock();
            st.connected = false;
            st.is_error = false;
            st.status_text = "Подключение...".to_string();
        }
        emit_status_with_sink(&sink, &shared);

        let conn_outcome = run_single_connection(
            &token,
            &device_id,
            &device_name,
            initial_vol,
            &shared,
            &sink,
            &on_action,
            &self_tx,
            &mut rx,
        )
        .await;

        {
            let mut st = shared.lock();
            st.connected = false;
        }

        match conn_outcome {
            ConnectionExit::ReconnectNow => {
                attempt = 0;
                server_backoff_ms.clear();
                forced_delay_secs = None;
                continue;
            }
            ConnectionExit::StopLoop => return,
            ConnectionExit::DisabledOrLoggedOut => {
                attempt = 0;
                continue;
            }
            ConnectionExit::ResetBackoffAndRetry => {
                attempt = 0;
                server_backoff_ms.clear();
                forced_delay_secs = None;
            }
            ConnectionExit::Failed {
                message,
                unauthorized,
                displaced,
                go_away_secs,
                backoff_ms,
                had_frames,
            } => {
                if had_frames {
                    attempt = 0;
                    server_backoff_ms.clear();
                }
                if !backoff_ms.is_empty() {
                    server_backoff_ms = backoff_ms;
                }
                if go_away_secs.is_some() {
                    forced_delay_secs = go_away_secs;
                }

                {
                    let mut st = shared.lock();
                    st.is_error = true;
                    st.status_text = message;
                }
                emit_status_with_sink(&sink, &shared);

                if unauthorized || displaced {
                    // Не крутим бесконечный цикл на невалидном токене/вытесненном устройстве;
                    // ждём смену токена или ручной Reconnect.
                    loop {
                        match rx.recv().await {
                            Some(WorkerMsg::Reconnect) => break,
                            Some(WorkerMsg::SetToken(t)) => {
                                handle_idle_msg(&shared, &sink, WorkerMsg::SetToken(t));
                                break;
                            }
                            Some(WorkerMsg::SetConfig {
                                enabled,
                                device_name,
                            }) => {
                                handle_idle_msg(
                                    &shared,
                                    &sink,
                                    WorkerMsg::SetConfig {
                                        enabled,
                                        device_name,
                                    },
                                );
                                break;
                            }
                            Some(other) => handle_idle_msg(&shared, &sink, other),
                            None => return,
                        }
                    }
                    continue;
                }
            }
        }

        attempt = attempt.saturating_add(1);
        let delay = if let Some(secs) = forced_delay_secs.take() {
            Duration::from_secs(secs.clamp(5, 300))
        } else if !server_backoff_ms.is_empty() {
            let idx = (attempt as usize)
                .saturating_sub(1)
                .min(server_backoff_ms.len() - 1);
            Duration::from_millis(server_backoff_ms[idx].clamp(1000, 120_000))
        } else {
            let secs = match attempt {
                1 => 2,
                2 => 5,
                3 => 10,
                4 => 30,
                _ => 60,
            };
            Duration::from_secs(secs)
        };

        let sleep = tokio::time::sleep(delay);
        tokio::pin!(sleep);
        loop {
            tokio::select! {
                _ = &mut sleep => break,
                msg = rx.recv() => match msg {
                    Some(WorkerMsg::Reconnect) => {
                        attempt = 0;
                        break;
                    }
                    Some(WorkerMsg::SetToken(t)) => {
                        handle_idle_msg(&shared, &sink, WorkerMsg::SetToken(t));
                        attempt = 0;
                        break;
                    }
                    Some(WorkerMsg::SetConfig { enabled, device_name }) => {
                        handle_idle_msg(&shared, &sink, WorkerMsg::SetConfig { enabled, device_name });
                        attempt = 0;
                        break;
                    }
                    Some(other) => handle_idle_msg(&shared, &sink, other),
                    None => return,
                }
            }
        }
    }
}

fn handle_idle_msg(
    shared: &Arc<Mutex<SharedYnisonState>>,
    sink: &Arc<dyn EventSink>,
    msg: WorkerMsg,
) {
    match msg {
        WorkerMsg::SetToken(t) => {
            shared.lock().token = t;
        }
        WorkerMsg::SetConfig {
            enabled,
            device_name,
        } => {
            let trimmed = device_name.trim();
            let mut st = shared.lock();
            st.enabled = enabled;
            if !trimmed.is_empty() {
                st.device_name = trimmed.to_string();
            }
        }
        WorkerMsg::PushLocalState(snap) => {
            let mut st = shared.lock();
            st.last_local_volume = f64::from(snap.volume.clamp(0.0, 1.0));
            st.last_local_snapshot = Some(snap);
        }
        WorkerMsg::PushLocalVolume(v) => {
            shared.lock().last_local_volume = f64::from(v.clamp(0.0, 1.0));
        }
        _ => {}
    }
    emit_status_with_sink(sink, shared);
}

enum ConnectionExit {
    ReconnectNow,
    ResetBackoffAndRetry,
    DisabledOrLoggedOut,
    StopLoop,
    Failed {
        message: String,
        unauthorized: bool,
        displaced: bool,
        go_away_secs: Option<u64>,
        backoff_ms: Vec<u64>,
        had_frames: bool,
    },
}

#[allow(clippy::too_many_arguments)]
async fn run_single_connection(
    token: &str,
    device_id: &str,
    device_name: &str,
    initial_vol: f64,
    shared: &Arc<Mutex<SharedYnisonState>>,
    sink: &Arc<dyn EventSink>,
    on_action: &Arc<dyn Fn(YnisonAction) + Send + Sync>,
    _self_tx: &mpsc::UnboundedSender<WorkerMsg>,
    rx: &mut mpsc::UnboundedReceiver<WorkerMsg>,
) -> ConnectionExit {
    // Фаза 1: Redirector
    let redirect_req =
        match build_ws_request(REDIRECT_URL, token, device_id, device_name, None, None) {
            Ok(r) => r,
            Err(e) => {
                return ConnectionExit::Failed {
                    message: format!("Ошибка запроса: {e}"),
                    unauthorized: false,
                    displaced: false,
                    go_away_secs: None,
                    backoff_ms: Vec::new(),
                    had_frames: false,
                };
            }
        };

    let (mut redirect_ws, _) = match connect_async(redirect_req).await {
        Ok(ok) => ok,
        Err(e) => {
            return ConnectionExit::Failed {
                message: format!("Нет связи с Ynison: {e}"),
                unauthorized: false,
                displaced: false,
                go_away_secs: None,
                backoff_ms: Vec::new(),
                had_frames: false,
            };
        }
    };

    let redirect_text = loop {
        match redirect_ws.next().await {
            Some(Ok(Message::Text(txt))) => break txt.to_string(),
            Some(Ok(Message::Ping(p))) => {
                let _ = redirect_ws.send(Message::Pong(p)).await;
            }
            Some(Ok(Message::Close(_))) | None => {
                return ConnectionExit::Failed {
                    message: "Сервер редиректора закрыл соединение".to_string(),
                    unauthorized: false,
                    displaced: false,
                    go_away_secs: None,
                    backoff_ms: Vec::new(),
                    had_frames: false,
                };
            }
            Some(Err(e)) => {
                return ConnectionExit::Failed {
                    message: format!("Ошибка редиректора: {e}"),
                    unauthorized: false,
                    displaced: false,
                    go_away_secs: None,
                    backoff_ms: Vec::new(),
                    had_frames: false,
                };
            }
            _ => {}
        }
    };
    let _ = redirect_ws.close(None).await;

    if let Some(err) = parse_server_error(&redirect_text) {
        return ConnectionExit::Failed {
            message: err.message,
            unauthorized: err.unauthorized,
            displaced: err.displaced,
            go_away_secs: err.go_away_secs,
            backoff_ms: err.backoff_ms,
            had_frames: false,
        };
    }

    let redirect: RedirectResponse = match serde_json::from_str(&redirect_text) {
        Ok(r) => r,
        Err(e) => {
            return ConnectionExit::Failed {
                message: format!("Неверный ответ редиректора: {e}"),
                unauthorized: false,
                displaced: false,
                go_away_secs: None,
                backoff_ms: Vec::new(),
                had_frames: false,
            };
        }
    };

    if redirect.host.is_empty() || redirect.redirect_ticket.is_empty() {
        return ConnectionExit::Failed {
            message: "Недействительный токен или пустой тикет Ynison".to_string(),
            unauthorized: true,
            displaced: false,
            go_away_secs: Some(30),
            backoff_ms: Vec::new(),
            had_frames: false,
        };
    }

    // Фаза 2: State WebSocket
    let state_url = format!(
        "wss://{}/ynison_state.YnisonStateService/PutYnisonState",
        redirect.host
    );
    let state_req = match build_ws_request(
        &state_url,
        token,
        device_id,
        device_name,
        Some(&redirect.redirect_ticket),
        (redirect.session_id != 0).then_some(redirect.session_id),
    ) {
        Ok(r) => r,
        Err(e) => {
            return ConnectionExit::Failed {
                message: format!("Ошибка адреса Ynison: {e}"),
                unauthorized: false,
                displaced: false,
                go_away_secs: None,
                backoff_ms: Vec::new(),
                had_frames: false,
            };
        }
    };

    let (ws, _) = match connect_async(state_req).await {
        Ok(ok) => ok,
        Err(e) => {
            return ConnectionExit::Failed {
                message: format!("Ошибка подключения к узлу Ynison: {e}"),
                unauthorized: false,
                displaced: false,
                go_away_secs: None,
                backoff_ms: Vec::new(),
                had_frames: false,
            };
        }
    };

    let (mut ws_write, mut ws_read) = ws.split();

    // Регистрируем устройство как пассивное, чтобы не затирать чужую очередь.
    let reg_req = build_registration_request(device_id, device_name, initial_vol);
    if let Ok(json) = serde_json::to_string(&reg_req)
        && let Err(e) = ws_write.send(Message::Text(json.into())).await
    {
        return ConnectionExit::Failed {
            message: format!("Ошибка регистрации в Ynison: {e}"),
            unauthorized: false,
            displaced: false,
            go_away_secs: None,
            backoff_ms: Vec::new(),
            had_frames: false,
        };
    }

    {
        let mut st = shared.lock();
        st.connected = true;
        st.is_error = false;
        st.status_text = "Подключено".to_string();
    }
    emit_status_with_sink(sink, shared);

    let keep_alive_secs = redirect
        .keep_alive_params
        .and_then(|k| k.keep_alive_time_seconds)
        .unwrap_or(DEFAULT_KEEP_ALIVE_SECS)
        .clamp(10, 120);
    let mut ping_interval = tokio::time::interval(Duration::from_secs(keep_alive_secs));
    ping_interval.tick().await;

    let mut had_frames = false;

    loop {
        tokio::select! {
            _ = ping_interval.tick() => {
                if let Err(e) = ws_write.send(Message::Ping(Vec::new().into())).await {
                    return ConnectionExit::Failed {
                        message: format!("Потеряна связь: {e}"),
                        unauthorized: false,
                        displaced: false,
                        go_away_secs: None,
                        backoff_ms: Vec::new(),
                        had_frames,
                    };
                }
            }
            frame = ws_read.next() => {
                match frame {
                    Some(Ok(Message::Text(txt))) => {
                        let text = txt.as_str();
                        if let Some(err) = parse_server_error(text) {
                            return ConnectionExit::Failed {
                                message: err.message,
                                unauthorized: err.unauthorized,
                                displaced: err.displaced,
                                go_away_secs: err.go_away_secs,
                                backoff_ms: err.backoff_ms,
                                had_frames,
                            };
                        }
                        if let Ok(resp) = serde_json::from_str::<PutYnisonStateResponse>(text) {
                            had_frames = true;
                            handle_server_response(resp, shared, sink, on_action);
                        }
                    }
                    Some(Ok(Message::Ping(p))) => {
                        let _ = ws_write.send(Message::Pong(p)).await;
                    }
                    Some(Ok(Message::Close(_))) | None => {
                        return ConnectionExit::ResetBackoffAndRetry;
                    }
                    Some(Err(e)) => {
                        return ConnectionExit::Failed {
                            message: format!("Разрыв соединения: {e}"),
                            unauthorized: false,
                            displaced: false,
                            go_away_secs: None,
                            backoff_ms: Vec::new(),
                            had_frames,
                        };
                    }
                    _ => {}
                }
            }
            cmd = rx.recv() => {
                let Some(msg) = cmd else {
                    let _ = ws_write.close().await;
                    return ConnectionExit::StopLoop;
                };
                match msg {
                    WorkerMsg::SetToken(t) => {
                        let changed = shared.lock().token != t;
                        shared.lock().token = t.clone();
                        if t.is_none() {
                            let _ = ws_write.close().await;
                            return ConnectionExit::DisabledOrLoggedOut;
                        }
                        if changed {
                            let _ = ws_write.close().await;
                            return ConnectionExit::ReconnectNow;
                        }
                    }
                    WorkerMsg::SetConfig { enabled, device_name } => {
                        let trimmed = device_name.trim().to_string();
                        let name_changed = {
                            let mut st = shared.lock();
                            let nc = !trimmed.is_empty() && st.device_name != trimmed;
                            st.enabled = enabled;
                            if !trimmed.is_empty() {
                                st.device_name = trimmed;
                            }
                            nc
                        };
                        emit_status_with_sink(sink, shared);
                        if !enabled {
                            let _ = ws_write.close().await;
                            return ConnectionExit::DisabledOrLoggedOut;
                        }
                        if name_changed {
                            let _ = ws_write.close().await;
                            return ConnectionExit::ReconnectNow;
                        }
                    }
                    WorkerMsg::Reconnect => {
                        let _ = ws_write.close().await;
                        return ConnectionExit::ReconnectNow;
                    }
                    WorkerMsg::PushLocalState(snap) => {
                        if let Some(req) = prepare_local_state_request(shared, snap)
                            && let Ok(json) = serde_json::to_string(&req)
                            && let Err(e) = ws_write.send(Message::Text(json.into())).await
                        {
                            return ConnectionExit::Failed {
                                message: format!("Ошибка отправки состояния: {e}"),
                                unauthorized: false,
                                displaced: false,
                                go_away_secs: None,
                                backoff_ms: Vec::new(),
                                had_frames,
                            };
                        }
                    }
                    WorkerMsg::PushLocalVolume(vol) => {
                        if let Some(req) = prepare_local_volume_request(shared, vol)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::PushHeartbeat { progress_ms, duration_ms, paused, playback_speed } => {
                        if let Some(req) = prepare_heartbeat_request(shared, progress_ms, duration_ms, paused, playback_speed)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::SelectDevice(target_id) => {
                        if let Some(req) = prepare_select_device_request(shared, &target_id)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::RemoteToggle => {
                        if let Some(req) = prepare_remote_toggle_request(shared)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::RemoteNext => {
                        if let Some(req) = prepare_remote_step_request(shared, 1)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::RemotePrev => {
                        if let Some(req) = prepare_remote_step_request(shared, -1)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::RemoteSeek(pos_ms) => {
                        if let Some(req) = prepare_remote_seek_request(shared, pos_ms)
                            && let Ok(json) = serde_json::to_string(&req)
                        {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                    WorkerMsg::RemoteVolume { device_id: target_id, volume } => {
                        let dev_id = shared.lock().device_id.clone();
                        let req = PutYnisonStateRequest {
                            update_volume_info: Some(UpdateVolumeInfo {
                                device_id: target_id,
                                volume_info: Some(DeviceVolume {
                                    volume: volume.clamp(0.0, 1.0),
                                    version: Some(new_version(&dev_id)),
                                }),
                            }),
                            player_action_timestamp_ms: unix_ms(),
                            rid: new_rid(),
                            activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
                            ..Default::default()
                        };
                        if let Ok(json) = serde_json::to_string(&req) {
                            let _ = ws_write.send(Message::Text(json.into())).await;
                        }
                    }
                }
            }
        }
    }
}

fn prepare_local_state_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    snap: LocalPlaybackSnapshot,
) -> Option<PutYnisonStateRequest> {
    let mut st = shared.lock();
    st.last_local_volume = f64::from(snap.volume.clamp(0.0, 1.0));
    let cur_track_id = snap
        .current_index
        .and_then(|i| snap.tracks.get(i))
        .map(|t| t.id.clone())
        .unwrap_or_default();
    let is_self_active =
        !st.device_id.is_empty() && st.active_device_id.as_deref() == Some(st.device_id.as_str());

    if !is_self_active && !snap.intercept {
        st.last_local_snapshot = Some(snap);
        return None;
    }

    let device_id = st.device_id.clone();
    let device_name = st.device_name.clone();
    let player_state = build_player_state_from_snapshot(&device_id, &snap);

    if !cur_track_id.is_empty() {
        st.watermarks
            .record(cur_track_id, snap.progress_ms, snap.paused);
    }
    st.last_local_snapshot = Some(snap.clone());

    if !is_self_active && snap.intercept {
        st.active_device_id = Some(device_id.clone());
        return Some(PutYnisonStateRequest {
            update_full_state: Some(UpdateFullState {
                player_state: Some(player_state),
                is_currently_active: true,
                device: Some(UpdateDevice {
                    info: Some(DeviceInfo {
                        device_id: device_id.clone(),
                        title: device_name,
                        device_type: "WEB_DESKTOP".to_string(),
                        app_name: "ymusic".to_string(),
                        app_version: env!("CARGO_PKG_VERSION").to_string(),
                    }),
                    volume: f64::from(snap.volume.clamp(0.0, 1.0)),
                    capabilities: Some(DeviceCapabilities {
                        can_be_player: true,
                        can_be_remote_controller: true,
                        volume_granularity: REMOTE_VOLUME_STEPS,
                    }),
                    volume_info: Some(DeviceVolume {
                        volume: f64::from(snap.volume.clamp(0.0, 1.0)),
                        version: Some(new_version(&device_id)),
                    }),
                }),
            }),
            player_action_timestamp_ms: unix_ms(),
            rid: new_rid(),
            activity_interception_type: "INTERCEPT_EAGER",
            ..Default::default()
        });
    }

    Some(PutYnisonStateRequest {
        update_player_state: Some(UpdatePlayerState {
            player_state: Some(player_state),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_local_volume_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    vol: f32,
) -> Option<PutYnisonStateRequest> {
    let mut st = shared.lock();
    let clamped = f64::from(vol.clamp(0.0, 1.0));
    st.last_local_volume = clamped;
    if st.device_id.is_empty() || !st.connected {
        return None;
    }
    let dev_id = st.device_id.clone();
    Some(PutYnisonStateRequest {
        update_volume_info: Some(UpdateVolumeInfo {
            device_id: dev_id.clone(),
            volume_info: Some(DeviceVolume {
                volume: clamped,
                version: Some(new_version(&dev_id)),
            }),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_heartbeat_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    progress_ms: i64,
    duration_ms: i64,
    paused: bool,
    playback_speed: f64,
) -> Option<PutYnisonStateRequest> {
    let mut st = shared.lock();
    if st.device_id.is_empty() || st.active_device_id.as_deref() != Some(st.device_id.as_str()) {
        return None;
    }
    let cur_track_id = st
        .last_local_snapshot
        .as_ref()
        .and_then(|s| s.current_index.and_then(|i| s.tracks.get(i)))
        .map(|t| t.id.clone())
        .unwrap_or_default();
    if !cur_track_id.is_empty() {
        st.watermarks.record(cur_track_id, progress_ms, paused);
    }
    let dev_id = st.device_id.clone();
    Some(PutYnisonStateRequest {
        update_playing_status: Some(UpdatePlayingStatus {
            playing_status: Some(PlayingStatus {
                progress_ms: progress_ms.max(0),
                duration_ms: duration_ms.max(0),
                paused,
                playback_speed: if playback_speed <= 0.0 {
                    1.0
                } else {
                    playback_speed
                },
                version: Some(new_version(&dev_id)),
            }),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_select_device_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    target_id: &str,
) -> Option<PutYnisonStateRequest> {
    if target_id.trim().is_empty() {
        return None;
    }
    let st = shared.lock();
    let is_self_target = target_id == st.device_id;
    let has_remote_queue = st
        .latest_player_state
        .as_ref()
        .and_then(|p| p.player_queue.as_ref())
        .is_some_and(|q| !q.playable_list.is_empty());

    if is_self_target
        && !has_remote_queue
        && let Some(snap) = &st.last_local_snapshot
    {
        let player_state = build_player_state_from_snapshot(&st.device_id, snap);
        return Some(PutYnisonStateRequest {
            update_full_state: Some(UpdateFullState {
                player_state: Some(player_state),
                is_currently_active: true,
                device: Some(UpdateDevice {
                    info: Some(DeviceInfo {
                        device_id: st.device_id.clone(),
                        title: st.device_name.clone(),
                        device_type: "WEB_DESKTOP".to_string(),
                        app_name: "ymusic".to_string(),
                        app_version: env!("CARGO_PKG_VERSION").to_string(),
                    }),
                    volume: st.last_local_volume,
                    capabilities: Some(DeviceCapabilities {
                        can_be_player: true,
                        can_be_remote_controller: true,
                        volume_granularity: REMOTE_VOLUME_STEPS,
                    }),
                    volume_info: Some(DeviceVolume {
                        volume: st.last_local_volume,
                        version: Some(new_version(&st.device_id)),
                    }),
                }),
            }),
            player_action_timestamp_ms: unix_ms(),
            rid: new_rid(),
            activity_interception_type: "INTERCEPT_EAGER",
            ..Default::default()
        });
    }

    Some(PutYnisonStateRequest {
        update_active_device: Some(UpdateActiveDevice {
            device_id_optional: Some(target_id.to_string()),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_remote_toggle_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
) -> Option<PutYnisonStateRequest> {
    let st = shared.lock();
    let status = st.latest_player_state.as_ref()?.status.as_ref()?.clone();
    Some(PutYnisonStateRequest {
        update_playing_status: Some(UpdatePlayingStatus {
            playing_status: Some(PlayingStatus {
                paused: !status.paused,
                playback_speed: if status.playback_speed <= 0.0 {
                    1.0
                } else {
                    status.playback_speed
                },
                version: Some(new_version(&st.device_id)),
                ..status
            }),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_remote_step_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    delta: i32,
) -> Option<PutYnisonStateRequest> {
    let st = shared.lock();
    let ps = st.latest_player_state.as_ref()?;
    let queue = ps.player_queue.as_ref()?;
    let next_idx = neighbour_index(queue, delta)? as i32;
    let status = ps.status.as_ref();
    let paused = status.is_none_or(|s| s.paused);
    let speed = status.map_or(1.0, |s| {
        if s.playback_speed <= 0.0 {
            1.0
        } else {
            s.playback_speed
        }
    });
    let mut new_queue = queue.clone();
    new_queue.current_playable_index = next_idx;
    new_queue.version = Some(new_version(&st.device_id));
    Some(PutYnisonStateRequest {
        update_player_state: Some(UpdatePlayerState {
            player_state: Some(PlayerState {
                status: Some(PlayingStatus {
                    progress_ms: 0,
                    duration_ms: 0,
                    paused,
                    playback_speed: speed,
                    version: Some(new_version(&st.device_id)),
                }),
                player_queue: Some(new_queue),
            }),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn prepare_remote_seek_request(
    shared: &Arc<Mutex<SharedYnisonState>>,
    pos_ms: i64,
) -> Option<PutYnisonStateRequest> {
    let st = shared.lock();
    let status = st.latest_player_state.as_ref()?.status.as_ref()?.clone();
    let clamped = pos_ms.clamp(0, status.duration_ms.max(pos_ms).max(0));
    Some(PutYnisonStateRequest {
        update_playing_status: Some(UpdatePlayingStatus {
            playing_status: Some(PlayingStatus {
                progress_ms: clamped,
                version: Some(new_version(&st.device_id)),
                ..status
            }),
        }),
        player_action_timestamp_ms: unix_ms(),
        rid: new_rid(),
        activity_interception_type: "DO_NOT_INTERCEPT_BY_DEFAULT",
        ..Default::default()
    })
}

fn classify_and_apply_response(
    resp: PutYnisonStateResponse,
    st: &mut SharedYnisonState,
) -> Vec<YnisonAction> {
    let mut actions = Vec::new();
    let self_id = st.device_id.clone();
    let was_self_active =
        !self_id.is_empty() && st.active_device_id.as_deref() == Some(self_id.as_str());

    let devices_updated = !resp.devices.is_empty();
    if devices_updated {
        st.devices = resp.devices;
    }

    // Проверка disconnect sentinel (перенос на Станцию или сброс активного устройства)
    let is_disconnect_sentinel = resp
        .player_state
        .as_ref()
        .and_then(|p| p.status.as_ref())
        .and_then(|s| s.version.as_ref())
        .is_some_and(|v| v.device_id == DISCONNECT_SENTINEL_DEVICE_ID)
        && resp.active_device_id_optional.is_none();

    if is_disconnect_sentinel {
        st.active_device_id = None;
        if was_self_active {
            actions.push(YnisonAction::BecameInactive);
        }
    } else if let Some(active_id) = resp.active_device_id_optional.clone() {
        st.active_device_id = (!active_id.is_empty()).then_some(active_id);
    }

    let is_self_active =
        !self_id.is_empty() && st.active_device_id.as_deref() == Some(self_id.as_str());

    if was_self_active && !is_self_active && !is_disconnect_sentinel {
        actions.push(YnisonAction::BecameInactive);
    }

    // Удалённое изменение громкости нашего устройства
    if devices_updated
        && let Some(self_dev) = st
            .devices
            .iter()
            .find(|d| d.info.as_ref().is_some_and(|i| i.device_id == self_id))
        && let Some(vi) = &self_dev.volume_info
    {
        let authored_by_self = vi
            .version
            .as_ref()
            .is_some_and(|v| v.device_id == self_id || (v.device_id.is_empty() && v.version == 0));
        let volume = vi.volume.clamp(0.0, 1.0);
        if !authored_by_self && (volume - st.last_local_volume).abs() > f64::from(f32::EPSILON) {
            st.last_local_volume = volume;
            actions.push(YnisonAction::SetVolume(st.last_local_volume as f32));
        }
    }

    if resp.timestamp_ms > 0 {
        st.latest_timestamp_ms = resp.timestamp_ms;
    }

    if let Some(ps) = resp.player_state {
        st.latest_player_state = Some(ps.clone());

        if is_self_active {
            let status = ps.status.as_ref();
            let queue = ps.player_queue.as_ref();
            let cur_idx_opt = queue.and_then(|q| usize::try_from(q.current_playable_index).ok());
            let cur_track_id = queue
                .and_then(|q| cur_idx_opt.and_then(|i| q.playable_list.get(i)))
                .map(|p| p.playable_id.clone())
                .unwrap_or_default();

            let status_version = status.and_then(|s| s.version.as_ref());
            let authored_by_self = status_version.is_some_and(|v| v.device_id == self_id);
            let empty_version =
                status_version.is_none_or(|v| v.device_id.is_empty() && v.version == 0);
            let progress_ms = status.map_or(0, |s| s.progress_ms);
            let paused = status.is_none_or(|s| s.paused);

            let is_echo = authored_by_self
                || (empty_version
                    && st
                        .watermarks
                        .matches_echo(&cur_track_id, progress_ms, paused));

            if !is_echo {
                let repeat_mode = queue
                    .and_then(|q| q.options.as_ref())
                    .map_or(0, |o| repeat_mode_from_str(&o.repeat_mode));
                let shuffle = queue
                    .and_then(|q| q.shuffle_optional.as_ref())
                    .is_some_and(|s| !s.playable_indices.is_empty());

                let became_active_now = !was_self_active;
                let track_changed = !cur_track_id.is_empty()
                    && (st.last_applied_track_id.as_deref() != Some(cur_track_id.as_str())
                        || st.last_applied_index != queue.map(|q| q.current_playable_index));

                if (became_active_now || track_changed)
                    && let Some(q) = queue
                    && let Some(idx) = cur_idx_opt
                    && idx < q.playable_list.len()
                {
                    let track_ids: Vec<String> = q
                        .playable_list
                        .iter()
                        .map(|p| match &p.album_id_optional {
                            Some(alb) if !alb.is_empty() && !p.playable_id.contains(':') => {
                                format!("{}:{}", p.playable_id, alb)
                            }
                            _ => p.playable_id.clone(),
                        })
                        .collect();
                    st.last_applied_track_id = Some(cur_track_id);
                    st.last_applied_index = Some(q.current_playable_index);
                    st.last_applied_paused = Some(paused);
                    st.last_applied_progress_ms = Some(progress_ms);
                    st.last_applied_repeat = Some(repeat_mode);
                    st.last_applied_shuffle = Some(shuffle);

                    actions.push(YnisonAction::SyncQueueAndPlay {
                        track_ids,
                        current_index: idx,
                        progress_ms,
                        paused,
                        repeat_mode,
                        shuffle,
                    });
                } else {
                    if st.last_applied_paused != Some(paused) {
                        st.last_applied_paused = Some(paused);
                        actions.push(YnisonAction::SetPaused(paused));
                    }
                    if st
                        .last_applied_progress_ms
                        .is_none_or(|prev| (prev - progress_ms).abs() > 2000)
                    {
                        st.last_applied_progress_ms = Some(progress_ms);
                        actions.push(YnisonAction::SeekMs(progress_ms));
                    }
                }
            } else {
                st.last_applied_track_id = (!cur_track_id.is_empty()).then_some(cur_track_id);
                st.last_applied_index = queue.map(|q| q.current_playable_index);
                st.last_applied_paused = Some(paused);
                st.last_applied_progress_ms = Some(progress_ms);
            }
        } else {
            st.last_applied_track_id = None;
            st.last_applied_index = None;
            st.last_applied_paused = None;
            st.last_applied_progress_ms = None;
        }
    }

    actions
}

fn handle_server_response(
    resp: PutYnisonStateResponse,
    shared: &Arc<Mutex<SharedYnisonState>>,
    sink: &Arc<dyn EventSink>,
    on_action: &Arc<dyn Fn(YnisonAction) + Send + Sync>,
) {
    let actions = {
        let mut st = shared.lock();
        classify_and_apply_response(resp, &mut st)
    };
    emit_status_with_sink(sink, shared);
    for act in actions {
        on_action(act);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_redirect_and_state_with_string_or_number_int64() {
        let redirect_json = r#"{
            "host": "ynison-1.music.yandex.ru",
            "redirect_ticket": "tkt-123",
            "session_id": "9876543210123",
            "keep_alive_params": { "keep_alive_time_seconds": 30 }
        }"#;
        let r: RedirectResponse = serde_json::from_str(redirect_json).unwrap();
        assert_eq!(r.host, "ynison-1.music.yandex.ru");
        assert_eq!(r.session_id, 9876543210123);
        assert_eq!(
            r.keep_alive_params.unwrap().keep_alive_time_seconds,
            Some(30)
        );

        let state_json = r#"{
            "active_device_id_optional": "phone-1",
            "timestamp_ms": 1700000000123,
            "player_state": {
                "status": {
                    "progress_ms": "45100",
                    "duration_ms": 180000,
                    "paused": false,
                    "playback_speed": 1.0,
                    "version": { "device_id": "phone-1", "version": "111", "timestamp_ms": "1700000000100" }
                },
                "player_queue": {
                    "current_playable_index": 1,
                    "entity_id": "123",
                    "entity_type": "PLAYLIST",
                    "playable_list": [
                        { "playable_id": "10", "playable_type": "TRACK", "from": "m", "title": "A" },
                        { "playable_id": "20", "album_id_optional": "99", "playable_type": "TRACK", "from": "m", "title": "B" }
                    ],
                    "options": { "repeat_mode": "ALL" }
                }
            }
        }"#;
        let s: PutYnisonStateResponse = serde_json::from_str(state_json).unwrap();
        assert_eq!(s.timestamp_ms, 1700000000123);
        let st = s.player_state.unwrap();
        assert_eq!(st.status.as_ref().unwrap().progress_ms, 45100);
        assert_eq!(st.status.as_ref().unwrap().duration_ms, 180000);
        assert_eq!(st.player_queue.as_ref().unwrap().current_playable_index, 1);
    }

    #[test]
    fn watermark_suppresses_empty_version_echo_but_passes_external_seek() {
        let mut st = SharedYnisonState {
            device_id: "self-dev".into(),
            active_device_id: Some("self-dev".into()),
            last_applied_track_id: Some("100".into()),
            last_applied_index: Some(0),
            last_applied_paused: Some(false),
            last_applied_progress_ms: Some(10_000),
            ..Default::default()
        };
        st.watermarks.record("100".into(), 15_000, false);

        let echo_json = r#"{
            "active_device_id_optional": "self-dev",
            "player_state": {
                "status": {
                    "progress_ms": "15005",
                    "duration_ms": "200000",
                    "paused": false,
                    "playback_speed": 1.0,
                    "version": { "device_id": "", "version": "0", "timestamp_ms": "0" }
                },
                "player_queue": {
                    "current_playable_index": 0,
                    "playable_list": [{ "playable_id": "100", "playable_type": "TRACK", "from": "y", "title": "T" }]
                }
            }
        }"#;
        let echo_resp: PutYnisonStateResponse = serde_json::from_str(echo_json).unwrap();
        let actions = classify_and_apply_response(echo_resp, &mut st);
        assert!(actions.is_empty());

        let seek_json = r#"{
            "active_device_id_optional": "self-dev",
            "player_state": {
                "status": {
                    "progress_ms": "62000",
                    "duration_ms": "200000",
                    "paused": false,
                    "playback_speed": 1.0,
                    "version": { "device_id": "phone-1", "version": "999", "timestamp_ms": "1700000000" }
                },
                "player_queue": {
                    "current_playable_index": 0,
                    "playable_list": [{ "playable_id": "100", "playable_type": "TRACK", "from": "y", "title": "T" }]
                }
            }
        }"#;
        let seek_resp: PutYnisonStateResponse = serde_json::from_str(seek_json).unwrap();
        let actions = classify_and_apply_response(seek_resp, &mut st);
        assert!(matches!(actions.as_slice(), [YnisonAction::SeekMs(62000)]));
    }

    #[test]
    fn disconnect_sentinel_marks_self_inactive() {
        let mut st = SharedYnisonState {
            device_id: "self-dev".into(),
            active_device_id: Some("self-dev".into()),
            ..Default::default()
        };
        let json = r#"{
            "player_state": {
                "status": {
                    "progress_ms": "5000",
                    "duration_ms": "100000",
                    "paused": true,
                    "playback_speed": 1.0,
                    "version": {
                        "device_id": "server-paused-on-active-device-disconnecting",
                        "version": "1",
                        "timestamp_ms": "1"
                    }
                }
            }
        }"#;
        let resp: PutYnisonStateResponse = serde_json::from_str(json).unwrap();
        let actions = classify_and_apply_response(resp, &mut st);
        assert!(st.active_device_id.is_none());
        assert!(matches!(actions.as_slice(), [YnisonAction::BecameInactive]));
    }

    #[test]
    fn neighbour_index_respects_shuffle_and_repeat() {
        let q = PlayerQueue {
            current_playable_index: 2,
            entity_id: String::new(),
            entity_type: "VARIOUS".into(),
            playable_list: vec![
                Playable {
                    playable_id: "a".into(),
                    album_id_optional: None,
                    playable_type: "TRACK".into(),
                    from: String::new(),
                    title: "A".into(),
                    cover_url_optional: None,
                },
                Playable {
                    playable_id: "b".into(),
                    album_id_optional: None,
                    playable_type: "TRACK".into(),
                    from: String::new(),
                    title: "B".into(),
                    cover_url_optional: None,
                },
                Playable {
                    playable_id: "c".into(),
                    album_id_optional: None,
                    playable_type: "TRACK".into(),
                    from: String::new(),
                    title: "C".into(),
                    cover_url_optional: None,
                },
            ],
            options: Some(PlayerStateOptions {
                repeat_mode: "ALL".into(),
            }),
            entity_context: String::new(),
            shuffle_optional: Some(Shuffle {
                playable_indices: vec![2, 0, 1],
            }),
            version: None,
        };
        assert_eq!(neighbour_index(&q, 1), Some(0));
        assert_eq!(neighbour_index(&q, -1), Some(1));
    }

    #[test]
    fn remote_volume_applies_each_step_once_and_reaches_mute() {
        let mut st = SharedYnisonState {
            device_id: "pc".into(),
            last_local_volume: 0.11,
            ..Default::default()
        };
        for level in [0.01, 0.0, 0.01, 0.11, 0.21] {
            let update = serde_json::json!({"devices": [{
                "info": {"device_id": "pc"},
                "volume_info": {"volume": level, "version": {"device_id": "phone"}}
            }]});
            let apply = |st: &mut SharedYnisonState| {
                classify_and_apply_response(serde_json::from_value(update.clone()).unwrap(), st)
            };
            assert!(
                matches!(apply(&mut st).as_slice(), [YnisonAction::SetVolume(v)] if *v == level as f32)
            );
            assert!(apply(&mut st).is_empty());
        }
        st.last_local_volume = 0.8;
        let heartbeat = serde_json::from_str("{}").unwrap();
        assert!(classify_and_apply_response(heartbeat, &mut st).is_empty());
        assert_eq!(st.last_local_volume, 0.8);
    }

    #[test]
    fn registration_request_serializes_cleanly() {
        let req = build_registration_request("abc123", "ymusic-pc", 0.65);
        let val = serde_json::to_value(&req).unwrap();
        assert_eq!(
            val["activity_interception_type"],
            "DO_NOT_INTERCEPT_BY_DEFAULT"
        );
        assert_eq!(val["update_full_state"]["is_currently_active"], false);
        assert_eq!(
            val["update_full_state"]["device"]["capabilities"]["can_be_player"],
            true
        );
        assert_eq!(
            val["update_full_state"]["device"]["capabilities"]["volume_granularity"],
            10
        );
        assert!(val.get("update_active_device").is_none());
    }
}
