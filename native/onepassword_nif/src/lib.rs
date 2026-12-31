//! Runs the 1Password SDK core (a WASM module) inside the BEAM.
//!
//! The core takes JSON and returns JSON. This crate only moves bytes: all
//! knowledge of the messages lives in Elixir.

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

/// The only hosts the core may contact.
const ALLOWED_HOSTS: [&str; 3] = ["*.1password.com", "*.1password.ca", "*.1password.eu"];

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

fn compile() -> Result<CompiledPlugin, Error> {
    let manifest = Manifest::new([Wasm::data(CORE_WASM)])
        .with_allowed_hosts(ALLOWED_HOSTS.iter().map(|host| host.to_string()))
        .with_timeout(CALL_TIMEOUT);

    PluginBuilder::new(manifest)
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
        .compile()
}

/// Compiling takes about a second, so do it once per VM and share the result.
fn compiled() -> Result<&'static CompiledPlugin, String> {
    static COMPILED: OnceLock<Result<CompiledPlugin, String>> = OnceLock::new();
    COMPILED
        .get_or_init(|| compile().map_err(|e| e.to_string()))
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
    plugin
        .call::<&str, String>(&function, &input)
        .map_err(|e| e.to_string())
}

rustler::init!("Elixir.OnePassword.Core.Native");
