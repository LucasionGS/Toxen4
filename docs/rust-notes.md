# Rust notes

Background for reading and changing Toxen4's Rust code. The code itself stays free of tutorial comments, so the explanations live here. Each section is added when a phase first uses the concept.

## How the Rust side is laid out

```
rust/
  Cargo.toml            the workspace: lists the crates and shared settings
  Cargo.lock            exact dependency versions for the whole workspace (committed)
  toxen_native/         the one crate Flutter loads
    Cargo.toml
    src/
      lib.rs            crate root: declares the modules
      api/              everything Dart can call
        mod.rs
        ping.rs
      frb_generated.rs  written by flutter_rust_bridge, never edited by hand
  crates/               plain Rust crates added in later phases (toxen_dsp, toxen_hue…)
rust_builder/           Flutter plugin glue (cargokit) that compiles toxen_native per platform
```

| Term | Meaning | TypeScript analogy |
|---|---|---|
| **crate** | One compiled unit: a library or a program. Has its own `Cargo.toml`. | An npm package |
| **workspace** | Several crates that share one `Cargo.lock` and one `target/` build folder | An npm workspace / monorepo |
| **module** (`mod`) | A namespace inside a crate. A file `ping.rs` becomes module `ping` once its parent declares `mod ping;` | A file you can import from, but only after it's declared |
| `pub` | Visible outside the module. Everything is private by default | `export` |
| `use` | Brings a name into scope (`use crate::api::ping::ping;`) | `import` |
| `crate::` | Path from the root of the current crate | An absolute import from `src/` |

A module doesn't exist until its parent declares it. `lib.rs` says `pub mod api;`, which loads `api/mod.rs`, which says `pub mod ping;`, which loads `api/ping.rs`. A new file that isn't declared is ignored silently.

## How Dart calls Rust (flutter_rust_bridge)

1. A `pub fn` in `rust/toxen_native/src/api/` is the API. Nothing else is exposed.
2. `flutter_rust_bridge_codegen generate` reads those functions and writes two sides of glue: `rust/toxen_native/src/frb_generated.rs` and `lib/src/rust/` in Dart. Both are generated files. Run the command again after changing an API function.
3. `rust_builder/` is a small Flutter plugin. On `flutter build`, cargokit compiles `toxen_native` for the target (an `.so` on Linux and Android, a `.dll` on Windows, a static framework on Apple platforms, and `.wasm` on web), and Flutter bundles it.
4. At startup, Dart calls `RustLib.init()` once to load the library. After that, the generated Dart functions call Rust directly.

Two kinds of functions:

| Rust | Dart sees | Use it for |
|---|---|---|
| `pub fn ping() -> String` | `Future<String> ping()` | Anything that could take time. It runs on a Rust worker thread, so the UI never waits |
| `#[frb(sync)] pub fn version() -> String` | `String version()` | Trivial, instant functions only. It runs on the UI thread |

`#[...]` above an item is an **attribute**: an instruction to the compiler or to a tool. `#[frb(sync)]` is read by the codegen; `#[cfg(...)]` is read by the compiler (below).

## Ownership at the bridge

Rust tracks who owns every value. When a function takes a value by value (`fn f(s: String)`), the caller gives it away. When it takes a reference (`fn f(s: &str)`), the caller lends it and keeps it.

At the bridge, data crosses between two memory systems. The simple rule Toxen4 follows: **API functions take and return owned types** (`String`, `Vec<u8>`, structs that own their fields), not references. The bridge copies the value across and each side owns its copy. It costs a copy, but there are no lifetimes to reason about. Big buffers that would be expensive to copy every frame (audio data) get their own design when Phase 2 needs it.

| Owned (use at the bridge) | Borrowed (fine inside Rust) |
|---|---|
| `String` | `&str` |
| `Vec<T>` | `&[T]` |
| `Option<String>` | `Option<&str>` |

## Errors: `Result` and `?`

Rust has no exceptions. A function that can fail returns `Result<T, E>`: either `Ok(value)` or `Err(error)`.

```rust
fn read_config(path: &Path) -> Result<Config, Error> {
    let text = std::fs::read_to_string(path)?;
    let config = parse(&text)?;
    Ok(config)
}
```

The `?` after a call means: if this is an `Err`, return it from this function right now (converting the error type if needed). If it's `Ok`, unwrap the value and continue. It plays the role of `await` + `throw` in one character.

- `unwrap()` and `expect()` turn an `Err` into a crash (a **panic**). Toxen4 forbids `unwrap()` through clippy (`unwrap_used = "deny"`), because a panic inside the app library is a crash for the user.
- Each crate defines its own error enum with the `thiserror` crate. Each variant has a message that says how to fix the problem.
- The bridge turns an `Err` into a Dart exception, so Dart code uses ordinary `try`/`catch`.

## Compiling for some platforms only: `#[cfg]`

`#[cfg(...)]` includes an item only when a condition holds at compile time:

```rust
#[cfg(not(target_family = "wasm"))]
pub mod discord;
```

On the web build (`wasm32`), the `discord` module isn't compiled at all. Toxen4 uses this so the one bridge crate compiles to WebAssembly while still holding desktop-only modules. Cargo can do the same for dependencies:

```toml
[target.'cfg(not(target_family = "wasm"))'.dependencies]
discord-rich-presence = "1.1"
```

## Long jobs: streams and opaque handles

`toxen_decode` runs for seconds, reports progress and can be cancelled (`api/decode.rs`). Two bridge features cover that:

| Rust | Dart sees | Used for |
|---|---|---|
| A `sink: StreamSink<T>` parameter | The function returns `Stream<T>`; every `sink.add(value)` is an event | Progress, then one final event. The function runs on a worker thread until it returns, and the stream closes then |
| `#[frb(opaque)] pub struct DecodeCancel` | An object Dart holds but can't look inside; call `dispose()` when done | Sharing state with a running job. Dart calls `cancel()` (sync) while the decode reads the same `Arc<AtomicBool>` |

The last event carries the outcome (`DecodeStatus::Done`, `Failed` or `Cancelled`) instead of the function returning an
`Err`, so Dart reads one stream. Enums with fields would need the `freezed` package on the Dart side, so bridge types
stay plain structs and field-less enums.

## Day-to-day commands

| Command | Does |
|---|---|
| `cargo build` (in `rust/`) | Compiles the workspace for this machine |
| `cargo fmt` | Formats all Rust code (standard style, 4 spaces) |
| `cargo clippy` | The linter. Must report no warnings |
| `cargo test` | Runs `#[cfg(test)]` tests (pure logic only) |
| `flutter_rust_bridge_codegen generate` (in the repo root) | Regenerates the Dart and Rust glue after changing `api/` |
| `flutter run` / `flutter build <target>` | Builds Rust through cargokit automatically |
