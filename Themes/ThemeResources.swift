import Foundation

/// Finds a target's resource bundle. `Bundle.module` alone isn't enough in the Mac app: SwiftPM's version of it looks beside
/// the .app and in the build folder of the Mac that made it, then crashes, so a downloaded copy could fail to open.
enum ThemeResources {
    static var bundle: Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("SonicFlow_Themes.bundle"), let b = Bundle(url: url) { return b }
        return .module
    }
}
