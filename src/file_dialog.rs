//! Native file and message dialogs. On desktop this is `rfd`; Android has neither
//! rfd backend, so the picker stubs return `None` until Storage Access Framework
//! is wired in.

#[cfg(not(target_os = "android"))]
pub use rfd::{FileDialog, MessageButtons, MessageDialog, MessageLevel};

#[cfg(target_os = "android")]
mod android {
    use std::path::{Path, PathBuf};

    #[derive(Default)]
    pub struct FileDialog;

    impl FileDialog {
        pub fn new() -> Self {
            Self
        }
        pub fn set_title(self, _title: impl Into<String>) -> Self {
            self
        }
        pub fn add_filter(self, _name: impl Into<String>, _extensions: &[impl AsRef<str>]) -> Self {
            self
        }
        pub fn set_file_name(self, _name: impl Into<String>) -> Self {
            self
        }
        pub fn set_directory(self, _dir: impl AsRef<Path>) -> Self {
            self
        }
        pub fn pick_files(self) -> Option<Vec<PathBuf>> {
            log::info!("file dialog: pick_files is not available on Android yet");
            None
        }
        pub fn pick_file(self) -> Option<PathBuf> {
            log::info!("file dialog: pick_file is not available on Android yet");
            None
        }
        pub fn pick_folder(self) -> Option<PathBuf> {
            log::info!("file dialog: pick_folder is not available on Android yet");
            None
        }
        pub fn save_file(self) -> Option<PathBuf> {
            log::info!("file dialog: save_file is not available on Android yet");
            None
        }
    }

    #[derive(Clone, Copy)]
    pub enum MessageLevel {
        Info,
        Warning,
        Error,
    }

    #[derive(Clone, Copy)]
    pub enum MessageButtons {
        Ok,
    }

    #[derive(Default)]
    pub struct MessageDialog;

    impl MessageDialog {
        pub fn new() -> Self {
            Self
        }
        pub fn set_level(self, _level: MessageLevel) -> Self {
            self
        }
        pub fn set_title(self, _title: impl Into<String>) -> Self {
            self
        }
        pub fn set_description(self, _description: impl Into<String>) -> Self {
            self
        }
        pub fn set_buttons(self, _buttons: MessageButtons) -> Self {
            self
        }
        pub fn show(self) {}
    }
}

#[cfg(target_os = "android")]
pub use android::{FileDialog, MessageButtons, MessageDialog, MessageLevel};
