//! Android has no system tray: the setting is reported unsupported, as on a Linux
//! desktop with no StatusNotifier host.

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cmd {
    Click,
    Toggle,
    PlayPause,
    Next,
    Prev,
    Recognize,
    Quit,
}

#[derive(Debug)]
pub struct Unsupported(pub String);

impl std::fmt::Display for Unsupported {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for Unsupported {}

pub struct Tray {
    shown: bool,
}

impl Tray {
    pub fn new(_icon: &crate::appicon::Variant, _wait: bool, _wake: impl Fn() + Send + Sync + Clone + 'static) -> anyhow::Result<Self> {
        Err(Unsupported(crate::tr!("settings-tray-no-host").to_owned()).into())
    }

    pub fn visible(&self) -> bool {
        false
    }

    pub fn set_shown(&mut self, shown: bool) {
        self.shown = shown;
    }

    pub fn set_now(&mut self, _song: Option<(&str, &str)>, _playing: bool) {}
}

pub fn double_click_time() -> Duration {
    Duration::from_millis(500)
}

static PENDING: std::sync::Mutex<Vec<Cmd>> = std::sync::Mutex::new(Vec::new());
static INTERACTING: AtomicBool = AtomicBool::new(false);

pub fn take() -> Vec<Cmd> {
    std::mem::take(&mut *PENDING.lock().unwrap())
}

pub fn interacting() -> bool {
    INTERACTING.load(Ordering::Relaxed)
}

pub fn finish_interaction() {
    INTERACTING.store(false, Ordering::Relaxed);
}
