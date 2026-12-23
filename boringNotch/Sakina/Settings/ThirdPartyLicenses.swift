import AppKit

@MainActor
enum ThirdPartyLicenses {
    static func open() {
        guard let file = Bundle.main.url(forResource: "THIRD_PARTY_LICENSES", withExtension: nil),
              let textEdit = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
        else { return }
        NSWorkspace.shared.open([file], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }
}
