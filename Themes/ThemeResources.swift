import Foundation

/// Finds a target's resource bundle in the Mac app's Resources folder. `Bundle.module` looks there too since Swift 6.4, but older
/// ones look only beside the .app and in the build folder of the Mac that made it, then crash.
enum ThemeResources {
    static var bundle: Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("SonicFlow_Themes.bundle"), let b = Bundle(url: url) { return b }
        return .module
    }
}
