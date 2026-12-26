import Foundation

/// SwiftPM produces both flat and macOS-style resource bundles across toolchains.
enum PackagedResources {
    static func url(_ relativePath: String, in bundle: Bundle = .module) -> URL? {
        let components = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty, components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        let roots = [bundle.resourceURL, bundle.bundleURL,
                     bundle.bundleURL.appendingPathComponent("Contents/Resources")].compactMap { $0 }
        for root in roots {
            for directory in [root.appendingPathComponent("Resources"), root] {
                let candidate = directory.appendingPathComponent(relativePath)
                var isDirectory: ObjCBool = false
                if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                    return candidate
                }
            }
        }
        return nil
    }
}
