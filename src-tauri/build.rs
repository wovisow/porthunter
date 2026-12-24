fn main() {
    #[cfg(target_os = "macos")]
    cc::Build::new().file("identity.c").compile("identity");
    tauri_build::build()
}
