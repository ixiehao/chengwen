import AppKit
import Foundation
import CryptoKit

guard CommandLine.arguments.count == 5 else {
    fatalError("Usage: export-tabler.swift <selected-svg-directory> <output-directory> <version> <official-commit>")
}
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let version = CommandLine.arguments[3], commit = CommandLine.arguments[4]
guard version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil,
      commit.range(of: #"^[0-9a-f]{40}$"#, options: .regularExpression) != nil else { fatalError("Invalid version or official commit") }
func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
var icons: [[String: String]] = []
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
for url in try FileManager.default.contentsOfDirectory(at:source,includingPropertiesForKeys:nil).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where url.pathExtension == "svg" {
    guard let image=NSImage(contentsOf:url),let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:96,pixelsHigh:96,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),let context=NSGraphicsContext(bitmapImageRep:bitmap) else{fatalError("Tabler asset could not be decoded")}
    NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=context
    image.draw(in:NSRect(x:0,y:0,width:96,height:96))
    NSGraphicsContext.restoreGraphicsState()
    guard let data=bitmap.representation(using:.png,properties:[:]) else{fatalError("PNG export failed")}
    try data.write(to:output.appendingPathComponent(url.deletingPathExtension().lastPathComponent+".png"))
    icons.append(["name": url.deletingPathExtension().lastPathComponent, "svg_sha256": hash(try Data(contentsOf: url)), "png_sha256": hash(data)])
}
guard !icons.isEmpty else { fatalError("No selected Outline SVG resources") }
try Data(contentsOf:source.appendingPathComponent("LICENSE")).write(to:output.appendingPathComponent("LICENSE"),options:.atomic)
let manifest: [String: Any] = ["version": version, "source_commit": commit, "source": "https://github.com/tabler/tabler-icons/tree/\(commit)/icons/outline", "style": "Outline", "license": "MIT", "icons": icons]
try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: output.appendingPathComponent("manifest.json"), options: .atomic)
