//! Compile the UIKit bridge only for iOS. Other platforms get an empty stub so
//! the workspace still builds on desktop.

fn main() {
    let target = std::env::var("TARGET").unwrap_or_default();
    let is_ios = target.contains("apple-ios");
    let source = if is_ios {
        "src/bridge.mm"
    } else {
        "src/stub.c"
    };

    let mut build = cc::Build::new();
    build.file(source).warnings(false);

    if is_ios {
        build
            .flag("-fobjc-arc")
            .flag("-framework")
            .flag("Foundation")
            .flag("-framework")
            .flag("UIKit")
            .flag("-framework")
            .flag("UniformTypeIdentifiers")
            .flag("-framework")
            .flag("CoreGraphics");
    }

    build.compile("opensc2k_ios_bridge");
    println!("cargo:rerun-if-changed={source}");

    if is_ios {
        // Rust's iOS link line uses -nodefaultlibs, so the frameworks and the
        // C++/Objective-C runtime must be named explicitly here.
        for framework in [
            "Foundation",
            "UIKit",
            "UniformTypeIdentifiers",
            "CoreGraphics",
        ] {
            println!("cargo:rustc-link-lib=framework={framework}");
        }
        println!("cargo:rustc-link-lib=objc");
        println!("cargo:rustc-link-lib=c++");
    }
}
