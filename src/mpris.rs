#[cfg(target_os = "linux")]
use parking_lot::Mutex;
#[cfg(target_os = "linux")]
use std::collections::HashMap;
#[cfg(target_os = "linux")]
use std::sync::Arc;

use tokio::runtime::Handle;
#[cfg(target_os = "linux")]
use tokio::sync::mpsc;
#[cfg(target_os = "linux")]
use zbus::interface;
#[cfg(target_os = "linux")]
use zbus::object_server::SignalEmitter;
#[cfg(target_os = "linux")]
use zbus::zvariant::{ObjectPath, Value};

#[cfg(target_os = "linux")]
const PATH: &str = "/org/mpris/MediaPlayer2";
#[cfg(target_os = "linux")]
const BUS_NAME: &str = "org.mpris.MediaPlayer2.ymusic";

#[derive(Clone, Debug)]
pub enum Action {
    Play,
    Pause,
    Toggle,
    Stop,
    Next,
    Prev,
    SeekRelative(f64),
    SeekAbsolute(f64),
    SetVolume(f32),
    Quit,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Meta {
    pub id: String,
    pub title: String,
    pub artists: String,
    pub duration_us: i64,
    pub cover_url: Option<String>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Status {
    #[default]
    Stopped,
    Playing,
    Paused,
}

#[cfg(target_os = "linux")]
impl Status {
    fn as_str(self) -> &'static str {
        match self {
            Self::Playing => "Playing",
            Self::Paused => "Paused",
            Self::Stopped => "Stopped",
        }
    }
}

#[cfg(target_os = "linux")]
#[derive(Default)]
struct Shared {
    status: Status,
    meta: Option<Meta>,
    position_us: i64,
    volume: f64,
}

#[cfg(target_os = "linux")]
enum Notify {
    MetadataAndStatus,
    Status,
    Volume,
}

#[cfg(not(any(target_os = "linux", target_os = "windows")))]
pub struct Mpris;

#[cfg(not(any(target_os = "linux", target_os = "windows")))]
impl Mpris {
    pub fn spawn(_rt: &Handle, _on_action: impl Fn(Action) + Send + Sync + 'static) -> Self {
        Self
    }

    pub fn set_track(&self, _meta: Meta, _status: Status) {}

    pub fn set_status(&self, _status: Status, _position_secs: f64) {}

    pub fn set_stopped(&self) {}

    pub fn set_volume(&self, _volume: f32) {}
}

#[cfg(target_os = "windows")]
pub struct Mpris {
    shared: Arc<Mutex<win_smtc::WinShared>>,
    hwnd: Arc<std::sync::atomic::AtomicIsize>,
}

#[cfg(target_os = "windows")]
impl Mpris {
    pub fn spawn(_rt: &Handle, on_action: impl Fn(Action) + Send + Sync + 'static) -> Self {
        let shared = Arc::new(Mutex::new(win_smtc::WinShared::default()));
        let hwnd = Arc::new(std::sync::atomic::AtomicIsize::new(0));
        win_smtc::spawn_thread(shared.clone(), hwnd.clone(), Arc::new(on_action));
        Self { shared, hwnd }
    }

    pub fn set_track(&self, meta: Meta, status: Status) {
        {
            let mut s = self.shared.lock();
            s.meta = Some(meta);
            s.status = status;
            s.position_secs = 0.0;
            s.dirty_meta = true;
            s.dirty_status = true;
        }
        win_smtc::wake(&self.hwnd);
    }

    pub fn set_status(&self, status: Status, position_secs: f64) {
        {
            let mut s = self.shared.lock();
            s.status = status;
            s.position_secs = position_secs.max(0.0);
            s.dirty_status = true;
        }
        win_smtc::wake(&self.hwnd);
    }

    pub fn set_stopped(&self) {
        {
            let mut s = self.shared.lock();
            s.status = Status::Stopped;
            s.position_secs = 0.0;
            s.dirty_status = true;
        }
        win_smtc::wake(&self.hwnd);
    }

    pub fn set_volume(&self, _volume: f32) {}
}

#[cfg(target_os = "windows")]
impl Drop for Mpris {
    fn drop(&mut self) {
        self.shared.lock().closed = true;
        win_smtc::quit(&self.hwnd);
    }
}

#[cfg(target_os = "windows")]
mod win_smtc {
    use std::ffi::c_void;
    use std::sync::Arc;
    use std::sync::atomic::{AtomicIsize, Ordering};

    use parking_lot::Mutex;
    use windows::Foundation::{TimeSpan, TypedEventHandler, Uri};
    use windows::Media::{
        MediaPlaybackStatus, MediaPlaybackType, PlaybackPositionChangeRequestedEventArgs,
        SystemMediaTransportControls, SystemMediaTransportControlsButton,
        SystemMediaTransportControlsButtonPressedEventArgs,
        SystemMediaTransportControlsTimelineProperties,
    };
    use windows::Storage::Streams::RandomAccessStreamReference;
    use windows::Win32::Foundation::{HWND, LPARAM, LRESULT, WPARAM};
    use windows::Win32::System::Com::{COINIT_APARTMENTTHREADED, CoInitializeEx, CoUninitialize};
    use windows::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows::Win32::System::WinRT::ISystemMediaTransportControlsInterop;
    use windows::Win32::UI::WindowsAndMessaging::{
        CW_USEDEFAULT, CreateWindowExW, DefWindowProcW, DestroyWindow, DispatchMessageW,
        GetMessageW, MSG, PostMessageW, PostQuitMessage, RegisterClassW, TranslateMessage,
        WINDOW_EX_STYLE, WM_APP, WNDCLASSW, WS_OVERLAPPEDWINDOW,
    };
    use windows::core::{HSTRING, PCWSTR, Ref, factory};

    use super::{Action, Meta, Status};

    const WM_APP_UPDATE: u32 = WM_APP + 1;
    const WM_APP_QUIT: u32 = WM_APP + 2;

    #[derive(Default)]
    pub struct WinShared {
        pub meta: Option<Meta>,
        pub status: Status,
        pub position_secs: f64,
        pub dirty_meta: bool,
        pub dirty_status: bool,
        pub closed: bool,
    }

    pub fn wake(hwnd: &AtomicIsize) {
        let raw = hwnd.load(Ordering::Acquire);
        if raw != 0 {
            unsafe {
                let _ = PostMessageW(
                    Some(HWND(raw as *mut c_void)),
                    WM_APP_UPDATE,
                    WPARAM(0),
                    LPARAM(0),
                );
            }
        }
    }

    pub fn quit(hwnd: &AtomicIsize) {
        let raw = hwnd.load(Ordering::Acquire);
        if raw != 0 {
            unsafe {
                let _ = PostMessageW(
                    Some(HWND(raw as *mut c_void)),
                    WM_APP_QUIT,
                    WPARAM(0),
                    LPARAM(0),
                );
            }
        }
    }

    pub fn spawn_thread(
        shared: Arc<Mutex<WinShared>>,
        hwnd_slot: Arc<AtomicIsize>,
        on_action: Arc<dyn Fn(Action) + Send + Sync>,
    ) {
        let _ = std::thread::Builder::new()
            .name("ymusic-smtc".into())
            .spawn(move || {
                let _ = run_loop(shared, hwnd_slot, on_action);
            });
    }

    unsafe extern "system" fn wnd_proc(
        hwnd: HWND,
        msg: u32,
        wparam: WPARAM,
        lparam: LPARAM,
    ) -> LRESULT {
        unsafe { DefWindowProcW(hwnd, msg, wparam, lparam) }
    }

    fn run_loop(
        shared: Arc<Mutex<WinShared>>,
        hwnd_slot: Arc<AtomicIsize>,
        on_action: Arc<dyn Fn(Action) + Send + Sync>,
    ) -> windows::core::Result<()> {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok();
        }
        struct ComGuard;
        impl Drop for ComGuard {
            fn drop(&mut self) {
                unsafe { CoUninitialize() };
            }
        }
        let _com = ComGuard;

        let class_name = HSTRING::from("YMusicSmtcWindowClass");
        let hmodule = unsafe { GetModuleHandleW(None)? };
        let wc = WNDCLASSW {
            lpfnWndProc: Some(wnd_proc),
            hInstance: hmodule.into(),
            lpszClassName: PCWSTR(class_name.as_ptr()),
            ..Default::default()
        };
        unsafe {
            let _ = RegisterClassW(&wc);
        }

        let hwnd = unsafe {
            CreateWindowExW(
                WINDOW_EX_STYLE(0),
                PCWSTR(class_name.as_ptr()),
                PCWSTR(HSTRING::from("YMusic").as_ptr()),
                WS_OVERLAPPEDWINDOW,
                CW_USEDEFAULT,
                CW_USEDEFAULT,
                0,
                0,
                None,
                None,
                Some(hmodule.into()),
                None,
            )?
        };

        let interop: ISystemMediaTransportControlsInterop =
            factory::<SystemMediaTransportControls, ISystemMediaTransportControlsInterop>()?;
        let smtc: SystemMediaTransportControls = unsafe { interop.GetForWindow(hwnd)? };

        let _ = smtc.SetIsEnabled(true);
        let _ = smtc.SetIsPlayEnabled(true);
        let _ = smtc.SetIsPauseEnabled(true);
        let _ = smtc.SetIsStopEnabled(true);
        let _ = smtc.SetIsNextEnabled(true);
        let _ = smtc.SetIsPreviousEnabled(true);

        let cb_btn = on_action.clone();
        let _btn_token = smtc.ButtonPressed(&TypedEventHandler::new(
            move |_sender, args: Ref<'_, SystemMediaTransportControlsButtonPressedEventArgs>| {
                if let Some(args) = args.as_ref()
                    && let Ok(btn) = args.Button()
                {
                    let action = match btn {
                        SystemMediaTransportControlsButton::Play => Some(Action::Play),
                        SystemMediaTransportControlsButton::Pause => Some(Action::Pause),
                        SystemMediaTransportControlsButton::Stop => Some(Action::Stop),
                        SystemMediaTransportControlsButton::Next => Some(Action::Next),
                        SystemMediaTransportControlsButton::Previous => Some(Action::Prev),
                        _ => None,
                    };
                    if let Some(a) = action {
                        cb_btn(a);
                    }
                }
                Ok(())
            },
        ))?;

        let cb_seek = on_action;
        let _seek_token = smtc.PlaybackPositionChangeRequested(&TypedEventHandler::new(
            move |_sender, args: Ref<'_, PlaybackPositionChangeRequestedEventArgs>| {
                if let Some(args) = args.as_ref()
                    && let Ok(ts) = args.RequestedPlaybackPosition()
                {
                    let secs = (ts.Duration as f64 / 10_000_000.0).max(0.0);
                    cb_seek(Action::SeekAbsolute(secs));
                }
                Ok(())
            },
        ))?;

        hwnd_slot.store(hwnd.0 as isize, Ordering::Release);
        apply_pending(&smtc, &shared);

        let mut msg = MSG::default();
        while unsafe { GetMessageW(&mut msg, None, 0, 0) }.as_bool() {
            if msg.message == WM_APP_QUIT || shared.lock().closed {
                unsafe { PostQuitMessage(0) };
                break;
            }
            if msg.message == WM_APP_UPDATE {
                apply_pending(&smtc, &shared);
                continue;
            }
            unsafe {
                let _ = TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        }

        hwnd_slot.store(0, Ordering::Release);
        let _ = smtc.SetIsEnabled(false);
        unsafe {
            let _ = DestroyWindow(hwnd);
        }
        Ok(())
    }

    fn apply_pending(smtc: &SystemMediaTransportControls, shared: &Mutex<WinShared>) {
        let (meta, status, position_secs, dirty_meta, dirty_status) = {
            let mut s = shared.lock();
            let dm = s.dirty_meta;
            let ds = s.dirty_status;
            s.dirty_meta = false;
            s.dirty_status = false;
            (s.meta.clone(), s.status, s.position_secs, dm, ds)
        };

        if dirty_meta && let Some(ref meta) = meta {
            if let Ok(updater) = smtc.DisplayUpdater() {
                let _ = updater.SetType(MediaPlaybackType::Music);
                if let Ok(music) = updater.MusicProperties() {
                    let _ = music.SetTitle(&HSTRING::from(&meta.title));
                    let _ = music.SetArtist(&HSTRING::from(&meta.artist));
                    let _ = music.SetAlbumTitle(&HSTRING::from(&meta.album));
                }
                if let Some(ref url) = meta.art_url
                    && let Ok(uri) = Uri::CreateUri(&HSTRING::from(url))
                    && let Ok(thumb) = RandomAccessStreamReference::CreateFromUri(&uri)
                {
                    let _ = updater.SetThumbnail(&thumb);
                }
                let _ = updater.Update();
            }
        }

        if dirty_status || dirty_meta {
            let win_status = match status {
                Status::Playing => MediaPlaybackStatus::Playing,
                Status::Paused => MediaPlaybackStatus::Paused,
                Status::Stopped => MediaPlaybackStatus::Stopped,
            };
            let _ = smtc.SetPlaybackStatus(win_status);

            let duration_100ns = meta
                .as_ref()
                .map(|m| m.duration_us.saturating_mul(10))
                .unwrap_or(0);
            let pos_100ns = (position_secs.max(0.0) * 10_000_000.0) as i64;
            if let Ok(timeline) = SystemMediaTransportControlsTimelineProperties::new() {
                let _ = timeline.SetStartTime(TimeSpan { Duration: 0 });
                let _ = timeline.SetMinSeekTime(TimeSpan { Duration: 0 });
                let _ = timeline.SetEndTime(TimeSpan {
                    Duration: duration_100ns,
                });
                let _ = timeline.SetMaxSeekTime(TimeSpan {
                    Duration: duration_100ns,
                });
                let _ = timeline.SetPosition(TimeSpan {
                    Duration: pos_100ns.min(duration_100ns.max(pos_100ns)),
                });
                let _ = smtc.UpdateTimelineProperties(&timeline);
            }
        }
    }
}

#[cfg(target_os = "linux")]
pub struct Mpris {
    shared: Arc<Mutex<Shared>>,
    tx: mpsc::UnboundedSender<Notify>,
}

#[cfg(target_os = "linux")]
impl Mpris {
    pub fn spawn(rt: &Handle, on_action: impl Fn(Action) + Send + Sync + 'static) -> Self {
        let shared = Arc::new(Mutex::new(Shared {
            volume: 0.7,
            ..Shared::default()
        }));
        let (tx, rx) = mpsc::unbounded_channel();
        let shared_bg = shared.clone();
        let on_action = Arc::new(on_action);

        rt.spawn(async move {
            let _ = serve(shared_bg, on_action, rx).await;
        });

        Self { shared, tx }
    }

    pub fn set_track(&self, meta: Meta, status: Status) {
        let mut s = self.shared.lock();
        s.meta = Some(meta);
        s.status = status;
        s.position_us = 0;
        drop(s);
        let _ = self.tx.send(Notify::MetadataAndStatus);
    }

    pub fn set_status(&self, status: Status, position_secs: f64) {
        let mut s = self.shared.lock();
        s.position_us = (position_secs * 1_000_000.0) as i64;
        if s.status != status {
            s.status = status;
            drop(s);
            let _ = self.tx.send(Notify::Status);
        }
    }

    pub fn set_stopped(&self) {
        let mut s = self.shared.lock();
        s.meta = None;
        s.status = Status::Stopped;
        s.position_us = 0;
        drop(s);
        let _ = self.tx.send(Notify::MetadataAndStatus);
    }

    pub fn set_volume(&self, volume: f32) {
        let mut s = self.shared.lock();
        s.volume = f64::from(volume.clamp(0.0, 1.0));
        drop(s);
        let _ = self.tx.send(Notify::Volume);
    }
}

#[cfg(target_os = "linux")]
async fn serve(
    shared: Arc<Mutex<Shared>>,
    on_action: Arc<dyn Fn(Action) + Send + Sync>,
    mut rx: mpsc::UnboundedReceiver<Notify>,
) -> zbus::Result<()> {
    let root = Root {
        on_action: on_action.clone(),
    };
    let player = PlayerIface { shared, on_action };

    let conn = zbus::connection::Builder::session()?
        .name(BUS_NAME)?
        .serve_at(PATH, root)?
        .serve_at(PATH, player)?
        .build()
        .await?;

    let iface_ref = conn
        .object_server()
        .interface::<_, PlayerIface>(PATH)
        .await?;

    while let Some(note) = rx.recv().await {
        let iface = iface_ref.get().await;
        let emitter = iface_ref.signal_emitter();
        match note {
            Notify::MetadataAndStatus => {
                let _ = iface.metadata_changed(emitter).await;
                let _ = iface.playback_status_changed(emitter).await;
                let _ = iface.can_play_changed(emitter).await;
                let _ = iface.can_pause_changed(emitter).await;
                let _ = iface.can_seek_changed(emitter).await;
                let _ = iface.can_go_next_changed(emitter).await;
                let _ = iface.can_go_previous_changed(emitter).await;
            }
            Notify::Status => {
                let _ = iface.playback_status_changed(emitter).await;
            }
            Notify::Volume => {
                let _ = iface.volume_changed(emitter).await;
            }
        }
    }

    Ok(())
}

#[cfg(target_os = "linux")]
struct Root {
    on_action: Arc<dyn Fn(Action) + Send + Sync>,
}

#[cfg(target_os = "linux")]
#[interface(name = "org.mpris.MediaPlayer2")]
impl Root {
    fn raise(&self) {}

    fn quit(&self) {
        (self.on_action)(Action::Quit);
    }

    #[zbus(property)]
    fn can_quit(&self) -> bool {
        true
    }

    #[zbus(property)]
    fn can_raise(&self) -> bool {
        false
    }

    #[zbus(property)]
    fn has_track_list(&self) -> bool {
        false
    }

    #[zbus(property)]
    fn identity(&self) -> &'static str {
        "ymusic"
    }

    #[zbus(property)]
    fn desktop_entry(&self) -> &'static str {
        "ymusic"
    }

    #[zbus(property)]
    fn supported_uri_schemes(&self) -> Vec<&'static str> {
        vec![]
    }

    #[zbus(property)]
    fn supported_mime_types(&self) -> Vec<&'static str> {
        vec!["audio/mpeg"]
    }
}

#[cfg(target_os = "linux")]
struct PlayerIface {
    shared: Arc<Mutex<Shared>>,
    on_action: Arc<dyn Fn(Action) + Send + Sync>,
}

#[cfg(target_os = "linux")]
#[interface(name = "org.mpris.MediaPlayer2.Player")]
impl PlayerIface {
    fn next(&self) {
        (self.on_action)(Action::Next);
    }

    fn previous(&self) {
        (self.on_action)(Action::Prev);
    }

    fn pause(&self) {
        (self.on_action)(Action::Pause);
    }

    fn play_pause(&self) {
        (self.on_action)(Action::Toggle);
    }

    fn stop(&self) {
        (self.on_action)(Action::Stop);
    }

    fn play(&self) {
        (self.on_action)(Action::Play);
    }

    async fn seek(&self, offset_us: i64, #[zbus(signal_emitter)] emitter: SignalEmitter<'_>) {
        let new_pos_us = {
            let mut s = self.shared.lock();
            s.position_us = (s.position_us + offset_us).max(0);
            s.position_us
        };
        (self.on_action)(Action::SeekRelative(offset_us as f64 / 1_000_000.0));
        let _ = Self::seeked(&emitter, new_pos_us).await;
    }

    async fn set_position(
        &self,
        _track_id: ObjectPath<'_>,
        position_us: i64,
        #[zbus(signal_emitter)] emitter: SignalEmitter<'_>,
    ) {
        let pos_us = position_us.max(0);
        self.shared.lock().position_us = pos_us;
        (self.on_action)(Action::SeekAbsolute(pos_us as f64 / 1_000_000.0));
        let _ = Self::seeked(&emitter, pos_us).await;
    }

    fn open_uri(&self, _uri: &str) {}

    #[zbus(signal)]
    async fn seeked(emitter: &SignalEmitter<'_>, position: i64) -> zbus::Result<()>;

    #[zbus(property)]
    fn playback_status(&self) -> &'static str {
        self.shared.lock().status.as_str()
    }

    #[zbus(property)]
    fn rate(&self) -> f64 {
        1.0
    }

    #[zbus(property)]
    fn minimum_rate(&self) -> f64 {
        1.0
    }

    #[zbus(property)]
    fn maximum_rate(&self) -> f64 {
        1.0
    }

    #[zbus(property)]
    fn volume(&self) -> f64 {
        self.shared.lock().volume
    }

    #[zbus(property)]
    fn set_volume(&self, value: f64) {
        let v = value.clamp(0.0, 1.0);
        self.shared.lock().volume = v;
        (self.on_action)(Action::SetVolume(v as f32));
    }

    #[zbus(property(emits_changed_signal = "false"))]
    fn position(&self) -> i64 {
        self.shared.lock().position_us
    }

    #[zbus(property)]
    fn can_go_next(&self) -> bool {
        self.shared.lock().meta.is_some()
    }

    #[zbus(property)]
    fn can_go_previous(&self) -> bool {
        self.shared.lock().meta.is_some()
    }

    #[zbus(property)]
    fn can_play(&self) -> bool {
        self.shared.lock().meta.is_some()
    }

    #[zbus(property)]
    fn can_pause(&self) -> bool {
        self.shared.lock().meta.is_some()
    }

    #[zbus(property)]
    fn can_seek(&self) -> bool {
        self.shared.lock().meta.is_some()
    }

    #[zbus(property)]
    fn can_control(&self) -> bool {
        true
    }

    #[zbus(property)]
    fn metadata(&self) -> HashMap<&'static str, Value<'static>> {
        let s = self.shared.lock();
        let mut map = HashMap::new();
        let Some(meta) = &s.meta else {
            return map;
        };
        let path_str = format!(
            "/org/mpris/MediaPlayer2/Track/{}",
            meta.id
                .chars()
                .map(|c| if c.is_ascii_alphanumeric() { c } else { '_' })
                .collect::<String>()
        );
        if let Ok(path) = ObjectPath::try_from(path_str) {
            map.insert("mpris:trackid", Value::from(path));
        }
        map.insert("xesam:title", Value::from(meta.title.clone()));
        let artists: Vec<String> = if meta.artists.is_empty() {
            vec![]
        } else {
            meta.artists.split(", ").map(str::to_string).collect()
        };
        map.insert("xesam:artist", Value::from(artists));
        map.insert("mpris:length", Value::from(meta.duration_us));
        if let Some(url) = &meta.cover_url {
            map.insert("mpris:artUrl", Value::from(url.clone()));
        }
        map
    }
}
