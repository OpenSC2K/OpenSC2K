//! iPadOS pointer bridge. On iOS this wraps the UIKit gesture recognizers in
//! src/bridge.mm; on other platforms the methods are harmless no-ops.

use godot::prelude::*;

#[cfg(target_os = "ios")]
unsafe extern "C" {
    fn osc2k_bridge_attach();
    fn osc2k_bridge_pointer(x: *mut f64, y: *mut f64);
    fn osc2k_bridge_take_scroll(x: *mut f64, y: *mut f64);
    fn osc2k_bridge_pick_sync_folder();
    fn osc2k_bridge_sync_folder(buffer: *mut i8, size: usize) -> *const i8;
    fn osc2k_bridge_quit();
}

struct OpenSc2kIosInput;

#[gdextension(entry_symbol = opensc2k_ios_input_init)]
unsafe impl ExtensionLibrary for OpenSc2kIosInput {}

#[derive(GodotClass)]
#[class(init, base = Object)]
pub struct IosInput {}

#[godot_api]
impl IosInput {
    /// Install the recognizers once, after the window exists.
    #[func]
    fn attach() {
        #[cfg(target_os = "ios")]
        unsafe {
            osc2k_bridge_attach()
        }
    }

    /// Last hover position in view points, or (-1, -1) when no pointer is seen.
    #[func]
    fn pointer_position() -> Vector2 {
        #[cfg(target_os = "ios")]
        unsafe {
            let mut x = 0.0;
            let mut y = 0.0;
            osc2k_bridge_pointer(&mut x, &mut y);
            return Vector2::new(x as f32, y as f32);
        }

        #[cfg(not(target_os = "ios"))]
        Vector2::new(-1.0, -1.0)
    }

    /// Consume the scroll accumulated since the previous call, in view points.
    #[func]
    fn take_scroll() -> Vector2 {
        #[cfg(target_os = "ios")]
        unsafe {
            let mut x = 0.0;
            let mut y = 0.0;
            osc2k_bridge_take_scroll(&mut x, &mut y);
            return Vector2::new(x as f32, y as f32);
        }

        #[cfg(not(target_os = "ios"))]
        Vector2::ZERO
    }

    /// Show the system folder picker for the iCloud sync folder.
    #[func]
    fn pick_sync_folder() {
        #[cfg(target_os = "ios")]
        unsafe {
            osc2k_bridge_pick_sync_folder()
        }
    }

    /// The chosen sync folder path, or empty when none was chosen yet.
    #[func]
    fn sync_folder_path() -> GString {
        #[cfg(target_os = "ios")]
        unsafe {
            let mut buffer = [0i8; 1024];
            osc2k_bridge_sync_folder(buffer.as_mut_ptr(), buffer.len());
            let value = std::ffi::CStr::from_ptr(buffer.as_ptr()).to_string_lossy();
            return GString::from(value.as_ref());
        }

        #[cfg(not(target_os = "ios"))]
        GString::new()
    }

    /// End the process. iPadOS has no public API to ask the system to close an
    /// app; the port calls exit after the normal save flow completes.
    #[func]
    fn quit() {
        #[cfg(target_os = "ios")]
        unsafe {
            osc2k_bridge_quit()
        }
    }
}
