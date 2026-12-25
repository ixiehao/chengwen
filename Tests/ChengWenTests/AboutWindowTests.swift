import AppKit
import XCTest
@testable import ChengWen

final class AboutWindowTests: XCTestCase {
    private func fixtureBundle(version: String?, build: String?) throws -> (Bundle, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("chengwen-about-" + UUID().uuidString + ".bundle")
        let contents = root.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleIdentifier": "local.chengwen.about-test", "CFBundlePackageType": "BNDL"]
        info["CFBundleShortVersionString"] = version
        info["CFBundleVersion"] = build
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return (try XCTUnwrap(Bundle(url: root)), root)
    }

    func testVersionReadsInstalledMetadataAndOmitsDuplicateOrMissingBuild() throws {
        for (version, build, expected) in [
            ("7.8.9", "42", "澄闻 7.8.9 (42)"),
            ("7.8.9", "7.8.9", "澄闻 7.8.9"),
            ("7.8.9", nil, "澄闻 7.8.9"),
            ("7.8.9", "  ", "澄闻 7.8.9"),
            (nil, "42", "澄闻 42"),
        ] {
            let (bundle, root) = try fixtureBundle(version: version, build: build)
            defer { try? FileManager.default.removeItem(at: root) }
            XCTAssertEqual(AboutVersion(bundle: bundle).clipboard, expected)
        }
    }

    func testResourceLookupSupportsFlatAndStructuredSwiftPMBundles() throws {
        for layout in ["Resources", "Contents/Resources", "Contents/Resources/Resources"] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("chengwen-resources-" + UUID().uuidString + ".bundle")
            defer { try? FileManager.default.removeItem(at: root) }
            let resources = root.appendingPathComponent(layout)
            try FileManager.default.createDirectory(at: resources.appendingPathComponent("Tabler"), withIntermediateDirectories: true)
            let contents = layout.hasPrefix("Contents/") ? root.appendingPathComponent("Contents") : root
            let info = ["CFBundleIdentifier": "local.chengwen.resource-test", "CFBundlePackageType": "BNDL"]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            let file = resources.appendingPathComponent("Tabler/manifest.json")
            try Data("synthetic resource".utf8).write(to: file)
            let bundle = try XCTUnwrap(Bundle(url: root))
            XCTAssertEqual(try XCTUnwrap(PackagedResources.url("Tabler/manifest.json", in: bundle)).standardizedFileURL,
                           file.standardizedFileURL)
            XCTAssertNil(PackagedResources.url("Tabler/missing.png", in: bundle))
            XCTAssertNil(PackagedResources.url("../Info.plist", in: bundle))
            XCTAssertNil(PackagedResources.url("/Info.plist", in: bundle))
        }
    }

    func testOfflineLicensesMatchProjectAndUpstreamNotices() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let document = AboutLicenses.text()
        for notice in AboutLicenses.notices {
            let source = notice.file == "LICENSE" ? root.appendingPathComponent("LICENSE")
                : root.appendingPathComponent("THIRD_PARTY/" + notice.file)
            XCTAssertTrue(document.contains(notice.title))
            XCTAssertTrue(document.contains(try String(contentsOf: source)))
        }
        XCTAssertFalse(document.contains("未能读取"))
        XCTAssertTrue(document.contains("FFmpeg 和 FFprobe 由用户另行安装"))
    }

    @MainActor private func views<T: NSView>(_ root: NSView, _ type: T.Type) -> [T] {
        ((root as? T).map { [$0] } ?? []) + root.subviews.flatMap { views($0, type) }
    }

    @MainActor private func button(_ id: String, in window: NSWindow) throws -> NSButton {
        try XCTUnwrap(views(try XCTUnwrap(window.contentView), NSButton.self)
            .first { $0.identifier?.rawValue == id })
    }

    @MainActor func testCopyAndOfficialLinksUseNativeButtonsAndExactValues() throws {
        _ = NSApplication.shared
        let pasteboard = NSPasteboard(name: .init("chengwen-about-test-" + UUID().uuidString))
        var opened: [URL] = []
        let window = AboutWindow(version: AboutVersion(version: "7.8.9", build: "42"),
                                 pasteboard: pasteboard, openURL: { opened.append($0); return true })
        defer { window.close(); pasteboard.releaseGlobally() }
        try button("about-copy-version", in: window).performClick(nil)
        XCTAssertEqual(pasteboard.string(forType: .string), "澄闻 7.8.9 (42)")
        XCTAssertEqual(pasteboard.pasteboardItems?.count, 1)
        for id in ["about-source", "about-feedback", "about-developer"] {
            try button(id, in: window).performClick(nil)
        }
        XCTAssertEqual(opened.map(\.absoluteString), [
            "https://github.com/ixiehao/chengwen",
            "https://github.com/ixiehao/chengwen/issues/new/choose",
            "https://github.com/ixiehao",
        ])
    }

    @MainActor func testNormalMenuReusesAboutWindowAndCommandWClosesIt() throws {
        _ = NSApplication.shared
        let owner = ApplicationDelegate()
        let main = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
                            styleMask: [.titled], backing: .buffered, defer: false)
        main.isReleasedWhenClosed = false
        main.appearance = NSAppearance(named: .darkAqua)
        owner.window = main
        let menu = owner.buildMenu()
        let item = try XCTUnwrap(menu.items.first?.submenu?.items.first)
        XCTAssertEqual(item.title, "关于澄闻")
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        let window = try XCTUnwrap(owner.aboutWindow)
        defer { window.close(); main.close() }
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), .darkAqua)
        main.appearance = NSAppearance(named: .aqua)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        XCTAssertTrue(owner.aboutWindow === window)
        XCTAssertEqual(window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), .aqua)
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13))
        XCTAssertTrue(window.performKeyEquivalent(with: event))
        XCTAssertFalse(window.isVisible)
    }

    @MainActor func testLicenseSheetSupportsOfflineSelectionAndEscape() async throws {
        _ = NSApplication.shared
        let window = AboutWindow()
        window.orderFront(nil)
        defer { window.close() }
        try button("about-licenses", in: window).performClick(nil)
        try await Task.sleep(nanoseconds: 80_000_000)
        let sheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(sheet.title, "许可与致谢")
        let text = try XCTUnwrap(views(try XCTUnwrap(sheet.contentView), NSTextView.self).first)
        XCTAssertFalse(text.isEditable)
        XCTAssertTrue(text.isSelectable)
        XCTAssertTrue(text.string.contains("Copyright"))
        sheet.cancelOperation(nil)
        for _ in 0..<100 where window.attachedSheet != nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(window.attachedSheet)
        XCTAssertTrue(window.isVisible)
        try button("about-licenses", in: window).performClick(nil)
        try await Task.sleep(nanoseconds: 80_000_000)
        let reopened = try XCTUnwrap(window.attachedSheet)
        try button("about-licenses-done", in: reopened).performClick(nil)
        for _ in 0..<100 where window.attachedSheet != nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(window.attachedSheet)
        try button("about-licenses", in: window).performClick(nil)
        try await Task.sleep(nanoseconds: 80_000_000)
        let accepted = try XCTUnwrap(window.attachedSheet)
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: [], timestamp: 0, windowNumber: accepted.windowNumber, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        let focusedText = try XCTUnwrap(views(try XCTUnwrap(accepted.contentView), NSTextView.self).first)
        XCTAssertTrue(accepted.makeFirstResponder(focusedText))
        focusedText.keyDown(with: event)
        for _ in 0..<100 where window.attachedSheet != nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(window.attachedSheet)
    }

    @MainActor func testIsolatedBundleRemainsInPreviewAfterAPlainRelaunch() {
        XCTAssertFalse(ApplicationDelegate.previewEnabled(arguments: [], info: [:]))
        XCTAssertTrue(ApplicationDelegate.previewEnabled(arguments: ["--ui-preview"], info: [:]))
        XCTAssertTrue(ApplicationDelegate.previewEnabled(arguments: [], info: ["ChengWenUIPreview": true]))
        XCTAssertFalse(ApplicationDelegate.previewEnabled(arguments: [], info: ["ChengWenUIPreview": "true"]))
    }

    @MainActor func testTabCyclesAllActionsAndEscapeClosesAboutWindow() throws {
        _ = NSApplication.shared
        let window = AboutWindow()
        defer { window.close() }
        window.makeKeyAndOrderFront(nil)
        let ids = ["about-copy-version", "about-source", "about-feedback", "about-developer", "about-licenses"]
        let controls = try ids.map { try button($0, in: window) }
        XCTAssertTrue(window.makeFirstResponder(controls[0]))
        for control in controls.dropFirst() + controls.prefix(1) {
            window.selectNextKeyView(nil)
            XCTAssertTrue(window.firstResponder === control,
                          "Tab should reach \(control.identifier?.rawValue ?? control.title)")
        }
        window.cancelOperation(nil)
        XCTAssertFalse(window.isVisible)
    }

    @MainActor func testCompactLayoutKeepsControlsReachableInBothAppearancesAndLongVersion() throws {
        _ = NSApplication.shared
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let version = AboutVersion(version: String(repeating: "long-version-", count: 16), build: "908")
            let window = AboutWindow(version: version)
            window.appearance = NSAppearance(named: appearance)
            defer { window.close() }
            let root = try XCTUnwrap(window.contentView)
            root.layoutSubtreeIfNeeded()
            XCTAssertEqual(root.bounds.width, 384, accuracy: 1)
            XCTAssertGreaterThan(root.bounds.height, 240)
            XCTAssertLessThan(root.bounds.height, 350)
            let ids = ["about-copy-version", "about-source", "about-feedback", "about-developer", "about-licenses"]
            let controls = try ids.map { try button($0, in: window) }
            for (index, control) in controls.enumerated() {
                let frame = control.convert(control.bounds, to: root)
                XCTAssertTrue(root.bounds.insetBy(dx: -1, dy: -1).contains(frame))
                XCTAssertGreaterThanOrEqual(frame.width, control.intrinsicContentSize.width - 1)
                XCTAssertTrue(control.acceptsFirstResponder)
                XCTAssertTrue(control.nextKeyView === controls[(index + 1) % controls.count])
            }
        }
    }
}
