//! Playback accounting and immutable recommendation provenance.
//!
//! Time is derived from consecutive, plausible media-position samples while
//! playing, not from the absolute playhead. A seek/reset only reanchors it.
use std::time::{Instant, SystemTime};

use crate::api::{Api, Track};
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct WaveOrigin {
    pub session_id: String,
    pub batch_id: String,
}

#[derive(Clone, Debug, Default)]
pub struct ListeningClock {
    last: Option<(Instant, f64, bool)>,
    pub played: f64,
    pub position: f64,
}

impl ListeningClock {
    pub fn reanchor(&mut self, position: f64) {
        if position.is_finite() && position >= 0.0 {
            self.position = position;
        }
        self.last = None;
    }

    pub fn observe(&mut self, at: Instant, position: f64, paused: bool, speed: f64) {
        if !position.is_finite() || position < 0.0 {
            return;
        }
        let speed = if speed.is_finite() && speed > 0.0 {
            speed
        } else {
            1.0
        };
        if let Some((before, previous, was_paused)) = self.last
            && !paused
            && !was_paused
        {
            let elapsed = at.saturating_duration_since(before).as_secs_f64();
            let advance = position - previous;
            // Allow up to a little decoder scheduling jitter, but do not
            // count forward seeks, backward seeks, or long missing samples.
            if elapsed <= 1.0 && advance > 0.0 && advance <= elapsed * speed + 0.20 {
                self.played += advance;
            }
        }
        self.position = position;
        self.last = Some((at, position, paused));
    }
}

#[derive(Clone)]
pub struct PlayEvent {
    pub uid: u64,
    pub track: Track,
    pub play_id: String,
    pub from: String,
    pub from_cache: bool,
    pub seek: bool,
    pub pause: bool,
    pub context: Option<String>,
    pub context_item: Option<String>,
    pub wave: Option<WaveOrigin>,
    pub started_at: SystemTime,
    pub timestamp: SystemTime,
    pub start_position: f64,
    pub total_played: f64,
    pub end_position: f64,
    pub reason: &'static str,
}

pub struct ActivePlay {
    pub generation: u64,
    pub api: Option<Api>,
    pub event: PlayEvent,
    pub started: bool,
    pub progress_enqueued: bool,
    pub clock: ListeningClock,
    pub finish_reason: Option<&'static str>,
}

impl ActivePlay {
    pub fn report(&self, reason: &'static str) -> PlayEvent {
        let mut event = self.event.clone();
        event.timestamp = SystemTime::now();
        event.reason = reason;
        event.total_played = self.clock.played;
        event.end_position = self.clock.position;
        event
    }
}

pub type BatchReceiver =
    tokio::sync::oneshot::Receiver<anyhow::Result<crate::api::RotorTracksBatch>>;

pub enum Work {
    WaveSkip {
        api: Api,
        origin: WaveOrigin,
        queue: [String; 2],
        played: f64,
        timestamp: SystemTime,
        reply: tokio::sync::oneshot::Sender<anyhow::Result<crate::api::RotorTracksBatch>>,
    },
    Play(Api, Box<PlayEvent>),
    Rotor {
        api: Api,
        origin: WaveOrigin,
        kind: &'static str,
        track: Option<String>,
        played: Option<f64>,
        track_length: Option<f64>,
        timestamp: SystemTime,
    },
    Flush(std::sync::mpsc::Sender<()>),
}

impl Work {
    pub async fn send(self) -> anyhow::Result<()> {
        use anyhow::Context;
        match self {
            Self::Play(api, event) => api.report_play(&event).await.with_context(|| {
                format!("playback telemetry ({} {})", event.track.id, event.reason)
            }),
            Self::WaveSkip {
                api,
                origin,
                queue,
                played,
                timestamp,
                reply,
            } => {
                let result = api.rotor_skip(&origin, &queue, played, timestamp).await;
                // The queue may already have enough tracks, but the skip must still be sent.
                if let Err(Err(err)) = reply.send(result) {
                    return Err(err.context("wave skip"));
                }
                Ok(())
            }
            Self::Rotor {
                api,
                origin,
                kind,
                track,
                played,
                track_length,
                timestamp,
            } => api
                .rotor_feedback_at(
                    &origin.session_id,
                    &origin.batch_id,
                    kind,
                    track.as_deref(),
                    played,
                    track_length,
                    timestamp,
                )
                .await
                .with_context(|| format!("wave telemetry ({kind})")),
            Self::Flush(sender) => {
                let _ = sender.send(());
                Ok(())
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;
    #[test]
    fn resume_pause_and_seek_do_not_inflate_listened_time() {
        let now = Instant::now();
        let mut clock = ListeningClock::default();
        let mut sample =
            |ms, pos, paused| clock.observe(now + Duration::from_millis(ms), pos, paused, 1.0);
        sample(0, 120.0, false);
        sample(100, 120.1, false);
        sample(200, 200.0, false);
        sample(300, 200.1, false);
        sample(400, 200.2, true);
        sample(500, 200.2, true);
        sample(600, 200.2, false);
        sample(700, 200.3, false);
        sample(800, 20.0, false);
        sample(900, 20.1, false);
        assert!((clock.played - 0.4).abs() < 1e-8);
        assert!((clock.position - 20.1).abs() < 1e-8);
        clock.reanchor(80.0);
        clock.observe(now + Duration::from_millis(1000), 80.0, false, 1.0);
        assert!((clock.played - 0.4).abs() < 1e-8);
    }

    #[test]
    fn stalls_and_missing_samples_are_not_assumed_to_be_playing() {
        let now = Instant::now();
        let mut clock = ListeningClock::default();
        clock.observe(now, 0.0, false, 1.0);
        clock.observe(now + Duration::from_millis(200), 0.0, false, 1.0);
        clock.observe(now + Duration::from_secs(15), 15.0, false, 1.0);
        assert_eq!(clock.played, 0.0);
    }
}
