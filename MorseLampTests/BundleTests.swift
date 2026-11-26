import Testing
import UIKit
@testable import MorseLamp

@MainActor
struct BundleTests {
    /// The icon is a layered `.icon` bundle; actool compiles it into `Assets.car` and also
    /// writes flat fallback PNGs named in `CFBundleIconFiles`. `UIImage(named:)` cannot
    /// return a layered icon (it throws "Need an imageRef"), so the test loads the flat file.
    @Test func appIconIsBundled() throws {
        let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
        let name = try #require(primary["CFBundleIconName"] as? String)
        #expect(name == "AppIcon")
        let files = try #require(primary["CFBundleIconFiles"] as? [String])
        let first = try #require(files.first)
        let url = try #require(Bundle.main.url(forResource: "\(first)@2x", withExtension: "png"))
        let image = try #require(UIImage(contentsOfFile: url.path))
        #expect(image.size.width > 0)
    }

    @Test func launchScreenUsesTheAppBackgroundColour() throws {
        let launch = try #require(Bundle.main.infoDictionary?["UILaunchScreen"] as? [String: Any])
        let colorName = try #require(launch["UIColorName"] as? String)
        #expect(colorName == "LaunchBackground")
        let color = try #require(UIColor(named: colorName))
        var dark: CGFloat = -1, light: CGFloat = -1
        #expect(color.resolvedColor(with: .init(userInterfaceStyle: .dark)).getWhite(&dark, alpha: nil))
        #expect(color.resolvedColor(with: .init(userInterfaceStyle: .light)).getWhite(&light, alpha: nil))
        #expect(abs(dark) < 0.001 && abs(light - 1) < 0.001, "dark=\(dark) light=\(light)")
    }

    @Test func declaresNoNonExemptEncryption() throws {
        let uses = try #require(Bundle.main.infoDictionary?["ITSAppUsesNonExemptEncryption"] as? Bool)
        #expect(uses == false)
    }

    @Test func supportsLiveActivities() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool == true)
    }

    /// App Store Connect rejects an extension whose version numbers differ from its app's.
    @Test func widgetExtensionIsEmbeddedWithMatchingVersions() throws {
        let folder = try #require(Bundle.main.builtInPlugInsURL)
        let widget = try #require(Bundle(url: folder.appendingPathComponent("MorseLampWidgets.appex")))
        #expect(widget.bundleIdentifier == "productions.huyakhuyak.MorseLamp.Widgets")
        for key in ["CFBundleVersion", "CFBundleShortVersionString"] {
            let ours = try #require(Bundle.main.object(forInfoDictionaryKey: key) as? String)
            #expect(widget.object(forInfoDictionaryKey: key) as? String == ours, "\(key)")
        }
        let point = (widget.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])?["NSExtensionPointIdentifier"] as? String
        #expect(point == "com.apple.widgetkit-extension")
    }

    /// The extension draws with the app's typeface, so it needs its own copies of the fonts.
    @Test func widgetExtensionCarriesTheFonts() throws {
        let folder = try #require(Bundle.main.builtInPlugInsURL)
        let widget = try #require(Bundle(url: folder.appendingPathComponent("MorseLampWidgets.appex")))
        let fonts = (widget.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []).map(\.lastPathComponent).sorted()
        #expect(fonts == ["Archivo-Black.ttf", "Archivo-Medium.ttf", "Archivo-SemiBold.ttf"])
    }
}
