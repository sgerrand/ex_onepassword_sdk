//! Leaves symbols that nobody needs out of the library, to make it smaller.
//!
//! The linker does this, not Rust's `strip` setting. On macOS, stripping after
//! the link left a misaligned string table, which the system loader refuses.

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    match std::env::var("CARGO_CFG_TARGET_OS").as_deref() {
        Ok("macos") => println!("cargo:rustc-link-arg-cdylib=-Wl,-x,-S"),
        Ok("linux") => println!("cargo:rustc-link-arg-cdylib=-Wl,--strip-all"),
        _ => {}
    }
}
