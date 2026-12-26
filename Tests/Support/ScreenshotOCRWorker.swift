import Foundation

@main struct ScreenshotOCRWorker {
    @MainActor static func main() {
        do {
            let arguments = CommandLine.arguments
            guard arguments.count >= 4 else { throw ScreenshotOCRError.invalidBitmap }
            let png = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
            let result = try ScreenshotOCREngine.recognize(png, languages: Array(arguments.dropFirst(3)))
            try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: arguments[2]), options: .withoutOverwriting)
        } catch {
            FileHandle.standardError.write(Data("Screenshot OCR worker failed: \(error)\n".utf8))
            exit(1)
        }
    }
}
