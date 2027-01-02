//! Runs the 1Password SDK core (a WASM module) inside the BEAM.
//!
//! The core takes JSON and returns JSON. This crate only moves bytes: all
//! knowledge of the messages lives in Elixir.

mod http;

use std::sync::{Mutex, OnceLock};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use extism::{
    CompiledPlugin, CurrentPlugin, Error, Manifest, Plugin, PluginBuilder, UserData, Val, ValType,
    Wasm,
};
use rustler::{Resource, ResourceArc};

static CORE_WASM: &[u8] = include_bytes!("../core/core.wasm");

// Without Git LFS, the file is a short text pointer. Stop the build if so.
const _: () = assert!(
    matches!(
        include_bytes!("../core/core.wasm"),
        [0, b'a', b's', b'm', ..]
    ),
    "core.wasm is not a WASM file. Install Git LFS, then run: git lfs pull"
);

/// Functions here replace the ones built in to Extism.
const EXTISM_NAMESPACE: &str = "extism:host/env";

/// Limit for one call into the core, including its HTTP requests.
const CALL_TIMEOUT: Duration = Duration::from_secs(60);

/// One instance of the core. It is single threaded, hence the lock.
struct Core(Mutex<Plugin>);

#[rustler::resource_impl]
impl Resource for Core {}

fn unix_time_ms(
    _plugin: &mut CurrentPlugin,
    _inputs: &[Val],
    outputs: &mut [Val],
    _data: UserData<()>,
) -> Result<(), Error> {
    let now = SystemTime::now().duration_since(UNIX_EPOCH)?;
    outputs[0] = Val::I64(now.as_millis() as i64);
    Ok(())
}

/// The core only uses this to show local times. We always report UTC.
fn utc_offset_seconds(
    _plugin: &mut CurrentPlugin,
    _inputs: &[Val],
    outputs: &mut [Val],
    _data: UserData<()>,
) -> Result<(), Error> {
    outputs[0] = Val::I64(0);
    Ok(())
}

fn random_fill(
    plugin: &mut CurrentPlugin,
    inputs: &[Val],
    outputs: &mut [Val],
    _data: UserData<()>,
) -> Result<(), Error> {
    let length = inputs[0]
        .i32()
        .ok_or_else(|| Error::msg("random_fill: expected an i32 length"))?;
    let mut bytes = vec![0u8; length as u32 as usize];
    getrandom::getrandom(&mut bytes)
        .map_err(|e| Error::msg(format!("random_fill: no system randomness: {e}")))?;
    let handle = plugin.memory_new(&bytes)?;
    outputs[0] = Val::I64(handle.offset() as i64);
    Ok(())
}

/// Extism keeps the compiled code in the user's cache folder, and fails if it
/// cannot make that folder. Some containers have a read-only disk or a user with
/// no home, so try again without the cache.
fn compile(wasm: &[u8]) -> Result<CompiledPlugin, Error> {
    builder(wasm)
        .compile()
        .or_else(|_| builder(wasm).with_cache_disabled().compile())
}

fn builder(wasm: &[u8]) -> PluginBuilder<'_> {
    let manifest = Manifest::new([Wasm::data(wasm)]).with_timeout(CALL_TIMEOUT);

    PluginBuilder::new(manifest)
        .with_function_in_namespace(
            EXTISM_NAMESPACE,
            "http_request",
            [ValType::I64, ValType::I64],
            [ValType::I64],
            UserData::new(()),
            http::http_request,
        )
        .with_function_in_namespace(
            EXTISM_NAMESPACE,
            "http_status_code",
            [],
            [ValType::I32],
            UserData::new(()),
            http::http_status_code,
        )
        .with_function_in_namespace(
            "op-extism-core",
            "random_fill_imported",
            [ValType::I32],
            [ValType::I64],
            UserData::new(()),
            random_fill,
        )
        .with_function_in_namespace(
            "op-now",
            "unix_time_milliseconds_imported",
            [],
            [ValType::I64],
            UserData::new(()),
            unix_time_ms,
        )
        .with_function_in_namespace(
            "zxcvbn",
            "unix_time_milliseconds_imported",
            [],
            [ValType::I64],
            UserData::new(()),
            unix_time_ms,
        )
        .with_function_in_namespace(
            "op-time",
            "utc_offset_seconds",
            [],
            [ValType::I64],
            UserData::new(()),
            utc_offset_seconds,
        )
}

/// On Alpine Linux, threads wait for each other to get memory. With many threads,
/// compiling takes longer than with a few: 7 seconds with 14, and 2.5 with 4.
fn limit_threads() {
    const MOST_THREADS: usize = 4;

    if cfg!(target_env = "musl") {
        let cpus = std::thread::available_parallelism().map_or(1, |n| n.get());
        // This only fails if the threads have started already. That does no harm.
        let _ = rayon::ThreadPoolBuilder::new()
            .num_threads(cpus.min(MOST_THREADS))
            .build_global();
    }
}

/// Compiling takes about a second, so do it once per VM and share the result.
fn compiled() -> Result<&'static CompiledPlugin, String> {
    static COMPILED: OnceLock<Result<CompiledPlugin, String>> = OnceLock::new();
    COMPILED
        .get_or_init(|| {
            limit_threads();
            compile(CORE_WASM).map_err(|e| e.to_string())
        })
        .as_ref()
        .map_err(Clone::clone)
}

#[rustler::nif(schedule = "DirtyCpu")]
fn new() -> Result<ResourceArc<Core>, String> {
    let plugin = Plugin::new_from_compiled(compiled()?).map_err(|e| e.to_string())?;
    Ok(ResourceArc::new(Core(Mutex::new(plugin))))
}

/// Calls block on the network, so they run on a dirty IO scheduler.
#[rustler::nif(schedule = "DirtyIo")]
fn call(core: ResourceArc<Core>, function: String, input: String) -> Result<String, String> {
    let mut plugin = core
        .0
        .lock()
        .map_err(|_| "the 1Password core crashed in an earlier call".to_string())?;
    run(&mut plugin, &function, &input)
}

fn run(plugin: &mut Plugin, function: &str, input: &str) -> Result<String, String> {
    plugin
        .call::<&str, String>(function, input)
        // The outer error can be a WASM backtrace. The first cause says what went wrong.
        .map_err(|e| e.root_cause().to_string())
}

rustler::init!("Elixir.OnePassword.Core.Native");

#[cfg(test)]
mod tests {
    use super::*;

    /// A guest that passes its input straight to `http_request`.
    const GUEST: &str = r#"(module
        (import "extism:host/env" "input_offset" (func $input (result i64)))
        (import "extism:host/env" "http_request" (func $http (param i64 i64) (result i64)))
        (func (export "run") (result i32)
            (drop (call $http (call $input) (i64.const 0)))
            (i32.const 0)))"#;

    #[test]
    fn guests_use_our_http_function() {
        let compiled = compile(GUEST.as_bytes()).unwrap();
        let mut plugin = Plugin::new_from_compiled(&compiled).unwrap();
        // Twice, as one failed call must not break the next.
        for _ in 0..2 {
            let error = run(&mut plugin, "run", r#"{"url":"https://example.com/"}"#).unwrap_err();
            // This text comes from src/http.rs. Extism words it differently.
            assert_eq!(error, "HTTP requests to example.com are not allowed");
        }
    }
}
