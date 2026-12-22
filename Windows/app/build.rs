// Gives the Windows executable its icon and version details.
fn main() {
    println!("cargo:rerun-if-changed=assets/icon.ico");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        let mut resource = winresource::WindowsResource::new();
        resource.set_icon("assets/icon.ico");
        resource.set("ProductName", "Omega Diagnose");
        resource.set("FileDescription", "Omega Diagnose");
        if let Err(error) = resource.compile() {
            println!("cargo:warning=no icon in the executable: {error}");
        }
    }
}
