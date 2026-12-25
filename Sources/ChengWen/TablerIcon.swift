import SwiftUI
import AppKit

enum TablerAssets {
    static let version: String = {
        guard let url = Bundle.module.resourceURL?.appendingPathComponent("Resources/Tabler/manifest.json"),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = manifest["version"] as? String else { return "未知版本" }
        return version
    }()
}

struct TablerIcon: View {
    let name:String
    var size:CGFloat=18
    init(_ name:String,size:CGFloat=18){self.name=name;self.size=size}
    init(name:String,size:CGFloat=18){self.name=name;self.size=size}
    var body: some View {
        let url=Bundle.module.resourceURL?.appendingPathComponent("Resources/Tabler/\(name).png")
        if let url=url,let image=NSImage(contentsOf:url) {
            Image(nsImage:image).resizable().renderingMode(.template).aspectRatio(contentMode:.fit).frame(width:size,height:size).accessibilityHidden(true)
        } else {
            Rectangle().stroke(lineWidth:1.5).frame(width:size-4,height:size-4).frame(width:size,height:size).accessibilityHidden(true)
        }
    }
}
