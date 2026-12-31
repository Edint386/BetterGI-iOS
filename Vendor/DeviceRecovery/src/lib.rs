//! Synchronous C interface. The app runs one operation on a private worker, never the main thread.
//! A scoped Tokio runtime and all network resources die on return, even after cancellation.
mod image;
mod pair;
mod restore;

use std::{
    ffi::{CStr, c_char, c_void},
    path::Path,
    slice,
    sync::Once,
    time::Duration,
};
use tracing as _; // No tracing at any level, including idevice's debug output.
const HOST: &str = "BetterGI for iOS";
type Result<T> = std::result::Result<T, Problem>;

#[repr(i32)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Problem {
    Cancelled = 1,
    Timeout = 2,
    Bonjour = 3,
    Pairing = 4,
    Keychain = 5,
    Record = 6,
    Route = 7,
    Handshake = 8,
    Rejected = 9,
    Tunnel = 10,
    Developer = 11,
    Image = 12,
    Refused = 13,
    Proxy = 14,
    Internet = 15,
    Disconnected = 16,
    Mount = 17,
    Internal = 18,
}

type Callback = extern "C" fn(*mut c_void, i32, *const u8, usize) -> bool;
struct Emitter {
    callback: Callback,
    context: *mut c_void,
}
impl Emitter {
    fn send(&self, event: i32, data: &[u8]) -> bool {
        (self.callback)(self.context, event, data.as_ptr(), data.len())
    }
    async fn cancelled(&self) {
        while self.send(0, &[]) {
            tokio::time::sleep(Duration::from_millis(150)).await
        }
    }
}

fn execute(
    action: i32,
    saved: &[u8],
    port: u16,
    root: Option<&Path>,
    emit: &Emitter,
) -> Result<()> {
    if !emit.send(0, &[]) {
        return Err(Problem::Cancelled);
    }
    let seconds = match action {
        1 => 300,
        2 => 22,
        3 if root.is_some() => 120,
        _ => return Err(Problem::Internal),
    };
    static PROVIDER: Once = Once::new();
    PROVIDER.call_once(|| {
        let _ = rustls::crypto::aws_lc_rs::default_provider().install_default();
    });
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .map_err(|_| Problem::Internal)?;
    runtime.block_on(async {
        let operation = async {
            match action {
                1 => pair::begin(emit, saved).await,
                2 => restore::run(emit, saved, port, None).await,
                _ => restore::run(emit, saved, port, root).await,
            }
        };
        tokio::select! {
            biased;
            _ = emit.cancelled()=>Err(Problem::Cancelled),
            result = tokio::time::timeout(Duration::from_secs(seconds),operation)=>
                result.map_err(|_| Problem::Timeout)?
        }
    })
}

/// # Safety
/// The caller owns all pointers through the synchronous return. The callback never escapes.
/// A non-null directory must be a NUL-terminated local UTF-8 path.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn bgi_recovery_run(
    action: i32,
    record: *const u8,
    count: usize,
    port: u16,
    directory: *const c_char,
    callback: Option<Callback>,
    context: *mut c_void,
) -> i32 {
    let Some(callback) = callback else {
        return Problem::Internal as i32;
    };
    if context.is_null() || count > 32768 || (record.is_null() && count > 0) {
        return Problem::Internal as i32;
    }
    let data = if count == 0 {
        &[]
    } else {
        unsafe { slice::from_raw_parts(record, count) }
    };
    let root = if directory.is_null() {
        None
    } else {
        unsafe { CStr::from_ptr(directory) }
            .to_str()
            .ok()
            .map(Path::new)
    };
    match execute(action, data, port, root, &Emitter { callback, context }) {
        Ok(()) => 0,
        Err(code) => code as i32,
    }
}

/// # Safety
/// The directory must be a NUL-terminated UTF-8 path valid through this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn bgi_recovery_image_valid(directory: *const c_char) -> bool {
    if directory.is_null() {
        return false;
    }
    let Ok(dir) = unsafe { CStr::from_ptr(directory) }.to_str() else {
        return false;
    };
    image::load(Path::new(dir)).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ptr::null_mut;
    extern "C" fn cancelled(_: *mut c_void, _: i32, _: *const u8, _: usize) -> bool {
        false
    }
    extern "C" fn active(_: *mut c_void, _: i32, _: *const u8, _: usize) -> bool {
        true
    }

    #[test]
    fn cancelled_pairing_drops_the_listener_without_publishing_or_saving() {
        #[derive(Default)]
        struct Probe {
            port: u16,
            unexpected: bool,
        }
        extern "C" fn inspect(ctx: *mut c_void, event: i32, data: *const u8, count: usize) -> bool {
            let probe = unsafe { &mut *ctx.cast::<Probe>() };
            match event {
                0 => probe.port == 0,
                1 => {
                    let bytes = unsafe { slice::from_raw_parts(data, count) };
                    let Ok(v) = serde_json::from_slice::<serde_json::Value>(bytes) else {
                        return false;
                    };
                    if v["txt"]["name"] == HOST && v["txt"]["identifier"] == v["name"] {
                        probe.port = v["port"].as_u64().unwrap_or(0) as u16;
                    }
                    probe.port != 0
                }
                _ => {
                    probe.unexpected = true;
                    false
                }
            }
        }
        let mut probe = Probe::default();
        let emitter = Emitter {
            callback: inspect,
            context: std::ptr::from_mut(&mut probe).cast(),
        };
        assert_eq!(execute(1, &[], 0, None, &emitter), Err(Problem::Cancelled));
        assert!(!probe.unexpected);
        assert_ne!(probe.port, 0);
        assert!(std::net::TcpListener::bind(("127.0.0.1", probe.port)).is_ok());
    }

    #[test]
    fn cancellation_and_input_checks_precede_network() {
        let mut events = Emitter {
            callback: cancelled,
            context: null_mut(),
        };
        for action in 1..=3 {
            assert_eq!(
                execute(action, &[], 49152, None, &events),
                Err(Problem::Cancelled)
            );
        }
        events.callback = active;
        assert_eq!(
            execute(0, &[], 49152, None, &events),
            Err(Problem::Internal)
        );
        assert_eq!(
            execute(3, &[], 49152, None, &events),
            Err(Problem::Internal)
        );
        assert_eq!(execute(2, &[], 80, None, &events), Err(Problem::Route));
        assert_eq!(execute(2, &[], 49152, None, &events), Err(Problem::Record));
    }
}
