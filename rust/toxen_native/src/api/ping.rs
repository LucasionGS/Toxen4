/// Returns a short message naming this crate's version and the platform it was compiled for.
///
/// Used at startup to show that the Rust library loaded on the current target.
pub fn ping() -> String {
    let os = match std::env::consts::OS {
        "" => "web",
        os => os,
    };
    format!(
        "toxen_native {} on {} {}",
        env!("CARGO_PKG_VERSION"),
        os,
        std::env::consts::ARCH
    )
}
