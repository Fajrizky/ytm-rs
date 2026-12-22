# Android (PoC)

Native Android port of Aeri using egui/eframe on `android-activity`'s NativeActivity,
built without Gradle: `cargo` builds `libytm_rs.so` (cdylib), `aapt2` links a manifest
with no Java code, and `apksigner` signs it.

## What works

- Launches on the Android 15 arm64 emulator and a Tecno CM7 (Android 16, 1080x2436,
  440 dpi).
- **Safe areas**: system bar and display cutout insets are read from Java
  (`src/android_insets.rs`), fed to egui through `RawInput.safe_area_insets`, and the
  root UI is laid out in `ctx.content_rect()`. On the Tecno that is 33 dp top (punch
  hole) and 16 dp bottom (gesture bar); the status/gesture areas stay clear.
- **Phone-width layout** (Android, narrow widths):
  - **No persistent sidebar rail.** Primary destinations (Home, Explore, Library,
    Listen together) live in a 56 dp bottom tab bar with icon + label and a shape
    indicator on the active tab. The sidebar becomes an overlay drawer opened from the
    top bar's menu button (opaque, scrim, outside tap or Escape closes, picking an item
    or a bottom tab closes). Settings and sign-in live in the drawer; the account
    button stays in the top bar.
  - The compact player bar stacks above the bottom tab bar while a track is loaded and
    is hidden when nothing is loaded; while Now Playing opens, the tab bar shrinks away
    and the player bar stays at the bottom.
  - Home/module headers: title on its own row with the section menu, `Play all` on a
    row below, shelf arrows dropped (touch swipes shelves).
  - Top bar: brand and forward button drop; `Search` short hint; the search box takes
    the whole row while focused or holding a query (back/refresh step aside), with a
    stable widget id so focus survives the relayout; suggestions and results get the
    full width; a 44 dp touch target for nav, search, clear, recognize, account.
  - Album/playlist headers stack: centred cover, full-width title/byline/metadata,
    wrapping action pills (Play/Shuffle/Radio/Select/Download/…), then Sort + Find.
  - Artist headers: shorter banner, smaller name, elided name and subscriber line
    inside the hero, wrapping action pills.
  - Now Playing: title spans the column in the stacked portrait layout.
  - Player bar: compact cover + title/artist + 44 dp previous/next and 48 dp
    play/pause; centred play only when no track is loaded.
  - Touch sizes: icon buttons, pills, chips, row 3-dot menus at least 44 dp on Android.
- Loads YouTube Music anonymously: home feed, explore, albums/playlists, search with
  suggestions, artist pages.
- Plays songs: streams resolve through innertube (visionOS Opus, HLS fallback on 403),
  decode via symphonia, output through cpal's AAudio host (`aaudio:-1`, 48 kHz stereo
  f32), loudness normalization, prefetch, lyrics, last-session resume.

## What is stubbed / not wired yet

- No background audio service / MediaSession: playback stops when Android
  backgrounds or freezes the app (needs a foreground service + JNI).
- Hardware Back does not dismiss Now Playing / the drawer yet (NativeActivity back
  wiring is missing).
- Gboard composition could not be fully verified: the keyboard opens and key input
  works (`adb shell input text`), but NativeActivity has limited `InputConnection`
  support.
- Sign-in (Google/Spotify): `login.rs` / `turnstile.rs` use desktop `tao` + `wry`
  child windows and are not used on Android. File pickers (`src/file_dialog.rs`) and
  the tray (`src/tray_android.rs`) are stubs; `rfd` uses that shim on Android.
- yt-dlp / Node, Sing/ONNX, downloads to public storage, video (OpenH264 path kept
  but untested on Android) are not addressed yet.
- Android entry: `src/lib.rs` (`android_main`, `YTM_DATA_DIR` = app internal data
  path). Desktop binary is a thin `src/main.rs` calling `ytm_rs::run_desktop()`.

## Build and run

Prerequisites: Android SDK (`platforms;android-35`, `build-tools;35.0.0`,
NDK `28.2.13676358`, platform-tools), `rustup target add aarch64-linux-android`,
`ANDROID_HOME` set, and an arm64 emulator/device.

```sh
bash android/build-apk.sh          # cargo build + strip + aapt2 + zip + zipalign + sign
adb -s <serial> install -r target/android/aeri-debug.apk
adb -s <serial> shell am start -n dev.aeri.app/android.app.NativeActivity
```

`android/env.sh` holds the NDK/toolchain env (linker wrappers for API 26, cc/ar and
bindgen args for `rquickjs`). The APK packages `libytm_rs.so` plus NDK's
`libc++_shared.so` (openh264 is C++), and uses vendored OpenSSL for reqwest/native-tls.

Debug logs: `adb logcat -s RustStdoutStderr` or `adb shell run-as dev.aeri.app cat files/aeri.log`.
