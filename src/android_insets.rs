//! Android system bar and display cutout insets, read on the Java main thread and
//! handed to egui as its safe-area insets so every `content_rect()` already excludes
//! the camera cutout and gesture navigation bar.

use std::sync::Mutex;
use std::sync::atomic::{AtomicI32, Ordering};

static LEFT: AtomicI32 = AtomicI32::new(0);
static TOP: AtomicI32 = AtomicI32::new(0);
static RIGHT: AtomicI32 = AtomicI32::new(0);
static BOTTOM: AtomicI32 = AtomicI32::new(0);

static WAKE: Mutex<Option<Box<dyn Fn() + Send + Sync>>> = Mutex::new(None);

/// Called once the egui context exists, so reading insets can repaint the first frame.
pub fn set_wake(f: Box<dyn Fn() + Send + Sync>) {
    *WAKE.lock().unwrap() = Some(f);
}

/// Whether the insets have been read. The navigation bar inset is the one that proves
/// the window is awake and its bars are laid out (a dozing device can report only a
/// cutout and no navigation bar).
pub fn ready() -> bool {
    BOTTOM.load(Ordering::Relaxed) > 0
}

/// The insets in points, or `None` until they are read (or on devices without any).
pub fn safe_area(ctx: &egui::Context) -> Option<egui::SafeAreaInsets> {
    let (l, t, r, b) = (LEFT.load(Ordering::Relaxed), TOP.load(Ordering::Relaxed), RIGHT.load(Ordering::Relaxed), BOTTOM.load(Ordering::Relaxed));
    if l + t + r + b <= 0 {
        return None;
    }
    let ppp = ctx.pixels_per_point().max(0.5);
    let pt = |px: i32| px as f32 / ppp;
    Some(egui::SafeAreaInsets(egui::epaint::MarginF32 { left: pt(l), right: pt(r), top: pt(t), bottom: pt(b) }))
}

/// Read the window's system bar and cutout insets from Java. Runs on the Java main
/// thread (posted via `AndroidApp::run_on_java_main_thread`).
pub fn query(vm: usize, activity: usize) {
    let jvm = match unsafe { jni::JavaVM::from_raw(vm as *mut _) } {
        Ok(jvm) => jvm,
        Err(e) => {
            log::warn!("android insets: no JavaVM: {e:?}");
            return;
        }
    };
    let mut env = match jvm.attach_current_thread_permanently() {
        Ok(env) => env,
        Err(e) => {
            log::warn!("android insets: attach failed: {e:?}");
            return;
        }
    };
    let activity = unsafe { jni::objects::JObject::from_raw(activity as jni::sys::jobject) };
    let (l, t, r, b) = match read(&mut env, &activity) {
        Ok(v) => v,
        Err(e) => {
            log::warn!("android insets: {e:?}");
            let _ = env.exception_clear();
            (0, 0, 0, 0)
        }
    };
    if l + t + r + b > 0 && l >= 0 && t >= 0 && r >= 0 && b >= 0 {
        let changed = (LEFT.load(Ordering::Relaxed), TOP.load(Ordering::Relaxed), RIGHT.load(Ordering::Relaxed), BOTTOM.load(Ordering::Relaxed)) != (l, t, r, b);
        LEFT.store(l, Ordering::Relaxed);
        TOP.store(t, Ordering::Relaxed);
        RIGHT.store(r, Ordering::Relaxed);
        BOTTOM.store(b, Ordering::Relaxed);
        if changed {
            log::info!("android insets: left {l} top {t} right {r} bottom {b} px");
        }
    }
    if let Some(wake) = WAKE.lock().unwrap().as_ref() {
        wake();
    }
}

fn read(env: &mut jni::JNIEnv, activity: &jni::objects::JObject) -> jni::errors::Result<(i32, i32, i32, i32)> {
    use jni::objects::JValue;
    let window = env.call_method(activity, "getWindow", "()Landroid/view/Window;", &[])?.l()?;
    let decor = env.call_method(&window, "getDecorView", "()Landroid/view/View;", &[])?.l()?;
    let insets = env.call_method(&decor, "getRootWindowInsets", "()Landroid/view/WindowInsets;", &[])?.l()?;
    if insets.is_null() {
        return Ok((0, 0, 0, 0));
    }
    // Android 11+: the bars and the display cutout as one mask (in pixels).
    let modern = (|| -> jni::errors::Result<(i32, i32, i32, i32)> {
        let ty = env.find_class("android/view/WindowInsets$Type")?;
        let sys = env.call_static_method(&ty, "systemBars", "()I", &[])?.i()?;
        let cut = env.call_static_method(&ty, "displayCutout", "()I", &[])?.i()?;
        let ins = env.call_method(&insets, "getInsets", "(I)Landroid/graphics/Insets;", &[JValue::Int(sys | cut)])?.l()?;
        let l = env.call_method(&ins, "getLeft", "()I", &[])?.i()?;
        let t = env.call_method(&ins, "getTop", "()I", &[])?.i()?;
        let r = env.call_method(&ins, "getRight", "()I", &[])?.i()?;
        let b = env.call_method(&ins, "getBottom", "()I", &[])?.i()?;
        Ok((l, t, r, b))
    })();
    match modern {
        Ok(v) => Ok(v),
        Err(_) => {
            // Android 10 and older: the deprecated system window insets.
            let _ = env.exception_clear();
            let l = env.call_method(&insets, "getSystemWindowInsetLeft", "()I", &[])?.i()?;
            let t = env.call_method(&insets, "getSystemWindowInsetTop", "()I", &[])?.i()?;
            let r = env.call_method(&insets, "getSystemWindowInsetRight", "()I", &[])?.i()?;
            let b = env.call_method(&insets, "getSystemWindowInsetBottom", "()I", &[])?.i()?;
            Ok((l, t, r, b))
        }
    }
}
