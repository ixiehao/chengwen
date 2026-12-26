import AppKit
import Foundation
@testable import ChengWen

/// The UI and its screenshot stay in the tested process. Only Vision runs in a
/// native worker when the test process is translated, where system OCR can fail.
@MainActor final class ScreenshotOCR {
    enum Execution { case automatic, nativeWorker }
    let usesNativeWorker: Bool
    private(set) var workerDirectory: URL?
    private var workerTask: Task<URL, Error>?

    init(execution: Execution = .automatic) {
        usesNativeWorker = execution == .nativeWorker || ScreenshotOCREngine.isTranslated
    }
    func close() {
        workerTask?.cancel(); workerTask = nil
        if let directory = workerDirectory { try? FileManager.default.removeItem(at: directory) }
        workerDirectory = nil
    }
    deinit {
        workerTask?.cancel()
        if let directory = workerDirectory { try? FileManager.default.removeItem(at: directory) }
    }
    private func worker() async throws -> URL {
        if let task = workerTask { return try await task.value }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("chengwen-ocr-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        workerDirectory = directory
        let testSources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let model = testSources.appendingPathComponent("ScreenshotOCRModel.swift")
        let source = testSources.deletingLastPathComponent().appendingPathComponent("Support/ScreenshotOCRWorker.swift")
        let binary = directory.appendingPathComponent("ScreenshotOCRWorker")
        let target = ScreenshotOCREngine.nativeArchitecture + "-apple-macos12.0"
        let task = Task { @MainActor in
            _ = try await NativeTool.run("/usr/bin/xcrun", ["swiftc", "-parse-as-library", "-target", target,
                model.path, source.path, "-o", binary.path], timeout: 120)
            return binary
        }
        workerTask = task
        return try await task.value
    }
    func recognize(_ bitmap: NSBitmapImageRep, languages: [String]) async throws -> ScreenshotOCRResult {
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw ScreenshotOCRError.invalidBitmap
        }
        let result: ScreenshotOCRResult
        if usesNativeWorker {
            let binary = try await worker()
            try Task.checkCancellation()
            let directory = binary.deletingLastPathComponent()
            let token = UUID().uuidString
            let input = directory.appendingPathComponent(token + ".png")
            let output = directory.appendingPathComponent(token + ".json")
            defer {
                try? FileManager.default.removeItem(at: input)
                try? FileManager.default.removeItem(at: output)
            }
            try png.write(to: input, options: .withoutOverwriting)
            _ = try await NativeTool.run(binary.path, [input.path, output.path] + languages, timeout: 120)
            result = try JSONDecoder().decode(ScreenshotOCRResult.self, from: Data(contentsOf: output))
            guard result.architecture == ScreenshotOCREngine.nativeArchitecture, !result.translated else {
                throw ScreenshotOCRError.unexpectedWorkerArchitecture
            }
        } else {
            result = try ScreenshotOCREngine.recognize(png, languages: languages)
        }
        guard result.imageSHA256 == ScreenshotOCREngine.digest(png),
              result.width == bitmap.pixelsWide, result.height == bitmap.pixelsHigh else {
            throw ScreenshotOCRError.mismatchedImage
        }
        return result
    }
}
