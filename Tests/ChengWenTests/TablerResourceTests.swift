import AppKit
import CryptoKit
import XCTest
@testable import ChengWen

@MainActor private final class IconAuditCanvas: NSView {
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }
}

final class TablerResourceTests: XCTestCase {
    struct Manifest: Decodable {
        struct Icon: Decodable { let name: String; let svg_sha256: String; let png_sha256: String }
        let version: String
        let source_commit: String
        let icons: [Icon]
    }

    private func catalogue() throws -> (URL, Manifest) {
        let directory = try XCTUnwrap(PackagedResources.url("Tabler/manifest.json")).deletingLastPathComponent()
        let data = try Data(contentsOf: directory.appendingPathComponent("manifest.json"))
        return (directory, try JSONDecoder().decode(Manifest.self, from: data))
    }

    func testShippedIconsMatchReviewedCatalogueAndOfflineVersion() throws {
        let (directory, manifest) = try catalogue()
        XCTAssertEqual(TablerAssets.version, manifest.version)
        XCTAssertEqual(manifest.source_commit.count, 40)
        XCTAssertEqual(Set(manifest.icons.map(\.name)).count, manifest.icons.count)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: directory.path)),
                       Set(["LICENSE", "manifest.json"] + manifest.icons.map { $0.name + ".png" }))
        for icon in manifest.icons {
            let data = try Data(contentsOf: directory.appendingPathComponent(icon.name + ".png"))
            XCTAssertEqual(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), icon.png_sha256)
            XCTAssertEqual(icon.svg_sha256.count, 64)
        }
        XCTAssertTrue(AboutLicenses.text().contains("Tabler Icons \(manifest.version) · MIT"))
    }

    @MainActor func testEveryIconDecodesAsTemplateAtSmallControlSizes() throws {
        let (_, manifest) = try catalogue()
        for icon in manifest.icons {
            for size: CGFloat in [12, 14, 18, 27] {
                let image = try XCTUnwrap(nativeControlImage(icon.name, size: size), icon.name)
                XCTAssertTrue(image.isTemplate)
                XCTAssertEqual(image.size, NSSize(width: size, height: size))
                let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
                NSGraphicsContext.restoreGraphicsState()
                let painted = (0..<Int(size)).reduce(0) { total, y in
                    total + (0..<Int(size)).filter { (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.1 }.count
                }
                XCTAssertGreaterThan(painted, 3, "\(icon.name) must remain visible at \(size) pt")
            }
        }
    }

    @MainActor func testIconControlsRenderInLightAndDarkAppearances() throws {
        _ = NSApplication.shared
        let (_, manifest) = try catalogue()
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 816, height: 384), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            defer { window.close() }
            let root = IconAuditCanvas(frame: NSRect(x: 0, y: 0, width: 816, height: 384))
            window.contentView = root
            for (index, icon) in manifest.icons.enumerated() {
                let x = CGFloat(index % 6) * 136, y = CGFloat(3 - index / 6) * 96
                let title = NSTextField(labelWithString: icon.name)
                title.font = .systemFont(ofSize: 11); title.alignment = .center
                title.frame = NSRect(x: x, y: y + 4, width: 136, height: 18)
                root.addSubview(title)
                for (offset, size) in [CGFloat(12), 18, 27].enumerated() {
                    let view = NSImageView(frame: NSRect(x: x + 16 + CGFloat(offset) * 38, y: y + 36, width: size, height: size))
                    view.image = try XCTUnwrap(nativeControlImage(icon.name, size: size))
                    view.contentTintColor = .labelColor; root.addSubview(view)
                }
            }
            root.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(root.bitmapImageRepForCachingDisplay(in: root.bounds))
            root.cacheDisplay(in: root.bounds, to: bitmap)
            XCTAssertGreaterThan(bitmap.pixelsWide, 0)
            XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)).alphaComponent, 0.9)
            if let path = ProcessInfo.processInfo.environment["CHENGWEN_ICON_AUDIT_DIR"] {
                let file = URL(fileURLWithPath: path).appendingPathComponent("icons-\(appearance.rawValue).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
            }
        }
    }
}
