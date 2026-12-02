import AppKit
#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif

@main private struct ProbeMain {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        precondition(MemoryLayout<LocalizedStringKey>.size == 32 && MemoryLayout<LocalizedStringKey>.stride == 32)
        let fallback: LocalizedStringKey = "untranslated 100%"
        precondition(fallback == LocalizedStringKey("untranslated 100%"))

        func labels(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(labels)
        }

        let directory = URL(fileURLWithPath: "/private/tmp/pomlet-localized-\(UUID().uuidString).bundle")
        let resources = directory.appendingPathComponent("Contents/Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let info = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>CFBundleIdentifier</key><string>org.pomlet.localized-probe</string><key>CFBundlePackageType</key><string>BNDL</string><key>CFBundleDevelopmentRegion</key><string>en</string></dict></plist>
        """
        try info.write(to: directory.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
        let strings = """
        "named-key" = "Named table translation";
        "hello %@ %@ 100%%" = "%2$@ / %1$@ 100%%";
        "text %@" = "Rendered %@";
        """
        try strings.write(to: resources.appendingPathComponent("Probe.strings"), atomically: true, encoding: .utf8)
        let bundle = Bundle(url: directory)!
        precondition(bundle.localizedString(forKey: "named-key", value: nil, table: "Probe") == "Named table translation")

        let host = NSHostingController(rootView: Text(fallback))
        let label = labels(host.view).first!
        precondition(label.stringValue == "untranslated 100%")
        host.rootView = Text("named-key", tableName: "Probe", bundle: bundle)
        precondition(labels(host.view).first === label && label.stringValue == "Named table translation")

        let first = "Ada"
        let second = "Grace"
        let interpolated: LocalizedStringKey = "hello \(first) \(second) 100%"
        host.rootView = Text(interpolated, tableName: "Probe", bundle: bundle)
        precondition(label.stringValue == "Grace / Ada 100%")
        let textInterpolation: LocalizedStringKey = "text \(Text(verbatim: "label"))"
        host.rootView = Text(textInterpolation, tableName: "Probe", bundle: bundle)
        precondition(label.stringValue == "Rendered label")
        let substring = first.dropFirst()
        let substringInterpolation: LocalizedStringKey = "substring \(substring)"
        host.rootView = Text(substringInterpolation)
        precondition(label.stringValue == "substring da")
        print("Localized string key frozen layout, fallback, named table lookup, reordered interpolation, percent escapes, Text/Substring arguments and native label updates: PASS")
    }
}
