import AppKit
import CryptoKit
import XCTest

final class ScreenshotOCRTests: XCTestCase {
    @MainActor private func bitmap(blank: Bool = false) throws -> NSBitmapImageRep {
        _ = NSApplication.shared
        let image = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 180,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: image))
        NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 640, height: 180).fill()
        if !blank {
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black]
            ("Visible keeper Alpha" as NSString).draw(at: NSPoint(x: 20, y: 115), withAttributes: attributes)
            ("完成登录并连接" as NSString).draw(at: NSPoint(x: 20, y: 40), withAttributes: attributes)
        }
        return image
    }
    @MainActor func testAutomaticOCRRecognizesRenderedChineseAndPreservesImageIdentity() async throws {
        let ocr = ScreenshotOCR(); defer { ocr.close() }
        let image = try bitmap()
        let png = try XCTUnwrap(image.representation(using: .png, properties: [:]))
        let result = try await ocr.recognize(image, languages: ["zh-Hans", "en-US"])
        XCTAssertEqual(result.width, 640); XCTAssertEqual(result.height, 180)
        XCTAssertEqual(result.imageSHA256, SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined())
        XCTAssertEqual(result.architecture, ScreenshotOCREngine.nativeArchitecture)
        XCTAssertFalse(result.translated)
        let label = try XCTUnwrap(result.observations.first { $0.candidates.contains { $0.contains("完成登录并连接") } })
        XCTAssertGreaterThan(label.boundingBox.width, 0)
        XCTAssertGreaterThan(label.boundingBox.height, 0)
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 1, height: 1).insetBy(dx: -0.001, dy: -0.001).contains(label.boundingBox))
    }
    @MainActor func testNativeWorkerReadsChangedPixelsAndCleansItsArtifacts() async throws {
        let ocr = ScreenshotOCR(execution: .nativeWorker); defer { ocr.close() }
        let image = try bitmap()
        let result = try await ocr.recognize(image, languages: ["en-US"])
        XCTAssertTrue(result.observations.contains { $0.candidates.contains { $0.filter { !$0.isWhitespace } == "VisiblekeeperAlpha" } })
        XCTAssertFalse(result.observations.contains { $0.candidates.contains { $0.contains("AbsentButton987") } })
        let blank = try await ocr.recognize(bitmap(blank: true), languages: ["en-US"])
        XCTAssertTrue(blank.observations.isEmpty, "An empty screenshot must not reuse a prior positive result")
        XCTAssertNotEqual(result.imageSHA256, blank.imageSHA256)
        let directory = try XCTUnwrap(ocr.workerDirectory)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .allSatisfy { !["png", "json"].contains($0.pathExtension) })
        ocr.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }
}
