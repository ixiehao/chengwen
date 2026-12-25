import AppKit

struct AboutVersion: Equatable {
    let version: String
    let build: String?

    init(version: String, build: String?) {
        self.version = version
        let value = build?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.build = value.flatMap { $0.isEmpty || $0 == version ? nil : $0 }
    }

    init(bundle: Bundle = .main) {
        let version = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let build = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let version, !version.isEmpty {
            self.init(version: version, build: build)
        } else if let build, !build.isEmpty {
            self.init(version: build, build: nil)
        } else {
            self.init(version: AppVersion.current, build: AppVersion.build)
        }
    }

    var label: String { "版本 " + number }
    var clipboard: String { "澄闻 " + number }
    private var number: String {
        guard let build else { return version }
        return "\(version) (\(build))"
    }
}

enum AboutLicenses {
    static let notices = [
        (title: "澄闻 · MIT", file: "LICENSE"),
        (title: "Tabler Icons \(TablerAssets.version) · MIT", file: "tabler-icons-LICENSE.txt"),
        (title: "TuneWeave 请求编码参考 · MIT", file: "TuneWeave-MIT.txt"),
        (title: "Listen1 音源协议参考 · MIT", file: "Listen1-MIT.txt"),
    ]

    static func text() -> String {
        let sections = notices.map { notice in
            let url = Bundle.module.resourceURL?.appendingPathComponent("Resources/Licenses/" + notice.file)
            guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else {
                return notice.title + "\n\n未能读取随包许可文件 \(notice.file)。请检查应用是否完整。"
            }
            return notice.title + "\n\n" + text
        }
        return sections.joined(separator: "\n\n────────────────────────\n\n")
            + "\n\n外部音频工具\n\nFFmpeg 和 FFprobe 由用户另行安装，许可取决于所用的构建版本。"
    }
}

@MainActor
class AboutPanel: NSWindow {
    override func cancelOperation(_ sender: Any?) { close() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func close() {
        attachedSheet?.close()
        if let parent = sheetParent { parent.endSheet(self) }
        super.close()
    }
}

@MainActor
private final class AboutButton: NSButton {
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
}

@MainActor
final class AboutWindow: AboutPanel {
    private let version: AboutVersion
    private let pasteboard: NSPasteboard
    private let openURL: (URL) -> Bool
    private let copyButton = AboutButton(title: "复制版本", target: nil, action: nil)
    private var linkURLs: [NSUserInterfaceItemIdentifier: URL] = [:]
    private var copyReset: DispatchWorkItem?
    private var licenseWindow: AboutLicenseWindow?

    init(version: AboutVersion = AboutVersion(), pasteboard: NSPasteboard? = nil,
         openURL: ((URL) -> Bool)? = nil) {
        self.version = version
        self.pasteboard = pasteboard ?? .general
        self.openURL = openURL ?? { NSWorkspace.shared.open($0) }
        super.init(contentRect: NSRect(x: 0, y: 0, width: 384, height: 300),
                   styleMask: [.titled, .closable], backing: .buffered, defer: false)
        title = "关于澄闻"
        identifier = NSUserInterfaceItemIdentifier("chengwen-about-window")
        titleVisibility = .hidden
        isReleasedWhenClosed = false
        autorecalculatesKeyViewLoop = false

        let icon = NSImageView()
        let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        icon.image = iconURL.flatMap(NSImage.init(contentsOf:)) ?? NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true

        let name = label("澄闻", size: 24, weight: .semibold)
        let number = label(version.label, size: 12)
        number.textColor = .secondaryLabelColor
        number.lineBreakMode = .byTruncatingMiddle
        number.toolTip = version.label
        number.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        copyButton.target = self
        copyButton.action = #selector(copyVersion)
        copyButton.bezelStyle = .rounded
        copyButton.controlSize = .small
        copyButton.font = .systemFont(ofSize: 11)
        copyButton.identifier = NSUserInterfaceItemIdentifier("about-copy-version")
        copyButton.setAccessibilityLabel("复制版本")
        copyButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        let versionRow = row([number, copyButton], spacing: 8)
        versionRow.widthAnchor.constraint(lessThanOrEqualToConstant: 336).isActive = true
        let heading = NSStackView(views: [icon, name, versionRow])
        heading.orientation = .vertical
        heading.alignment = .centerX
        heading.spacing = 6

        let description = NSTextField(wrappingLabelWithString: "免费开源的音乐搜索、下载与收藏工具。")
        description.font = .systemFont(ofSize: 13)
        description.alignment = .center
        description.preferredMaxLayoutWidth = 336
        description.setContentCompressionResistancePriority(.required, for: .vertical)

        let source = link("源代码", id: "about-source", url: "https://github.com/ixiehao/chengwen")
        let feedback = link("报告问题", id: "about-feedback", url: "https://github.com/ixiehao/chengwen/issues/new/choose")
        let developer = link("ixiehao", id: "about-developer", url: "https://github.com/ixiehao")
        let credit = label("开发者", size: 11)
        credit.textColor = .secondaryLabelColor
        developer.font = .systemFont(ofSize: 11)
        let licenses = AboutButton(title: "许可与致谢", target: self, action: #selector(showLicenses))
        licenses.isBordered = false
        licenses.font = .systemFont(ofSize: 11)
        licenses.contentTintColor = .linkColor
        licenses.identifier = NSUserInterfaceItemIdentifier("about-licenses")

        let footer = row([credit, developer, licenses], spacing: 8)
        let stack = NSStackView(views: [heading, description, row([source, feedback], spacing: 16), footer])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(stack)
        contentView = root
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -22),
        ])
        root.layoutSubtreeIfNeeded()
        setContentSize(NSSize(width: 384, height: root.fittingSize.height))
        center()
        let controls = [copyButton, source, feedback, developer, licenses]
        for index in controls.indices { controls[index].nextKeyView = controls[(index + 1) % controls.count] }
        initialFirstResponder = copyButton
    }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.alignment = .center
        return field
    }

    private func row(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = spacing
        return stack
    }

    private func link(_ title: String, id: String, url: String) -> AboutButton {
        let button = AboutButton(title: title, target: self, action: #selector(openLink(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(id)
        button.isBordered = false
        button.font = .systemFont(ofSize: 13)
        button.contentTintColor = .linkColor
        button.toolTip = url
        button.setAccessibilityRole(.link)
        linkURLs[NSUserInterfaceItemIdentifier(id)] = URL(string: url)!
        return button
    }

    @objc private func openLink(_ sender: NSButton) {
        guard let identifier = sender.identifier, let url = linkURLs[identifier] else { return }
        if !openURL(url) { NSSound.beep() }
    }

    @objc private func copyVersion() {
        copyReset?.cancel()
        pasteboard.clearContents()
        guard pasteboard.setString(version.clipboard, forType: .string) else { NSSound.beep(); return }
        copyButton.title = "已复制"
        copyButton.setAccessibilityLabel("复制版本")
        let reset = DispatchWorkItem { [weak self] in self?.copyButton.title = "复制版本" }
        copyReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: reset)
    }

    @objc private func showLicenses() {
        guard attachedSheet == nil else { return }
        let panel = AboutLicenseWindow()
        licenseWindow = panel
        beginSheet(panel)
    }

    override func close() {
        copyReset?.cancel()
        copyButton.title = "复制版本"
        super.close()
    }
}

@MainActor
private final class AboutLicenseTextView: NSTextView {
    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
           ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers ?? "") {
            window?.close()
            return
        }
        super.keyDown(with: event)
    }
}

@MainActor
private final class AboutLicenseWindow: AboutPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 560, height: 440),
                   styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        title = "许可与致谢"
        identifier = NSUserInterfaceItemIdentifier("chengwen-licenses-window")
        isReleasedWhenClosed = false
        minSize = NSSize(width: 420, height: 300)
        let text = AboutLicenseTextView()
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = false
        text.font = .systemFont(ofSize: 12)
        text.textColor = .textColor
        text.backgroundColor = .textBackgroundColor
        text.textContainerInset = NSSize(width: 18, height: 18)
        text.string = AboutLicenses.text()
        text.setAccessibilityLabel("澄闻与第三方组件的许可文本")
        text.isVerticallyResizable = true
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.documentView = text
        let heading = NSTextField(labelWithString: "许可与致谢")
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        let done = AboutButton(title: "完成", target: self, action: #selector(finish))
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        done.identifier = NSUserInterfaceItemIdentifier("about-licenses-done")
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 440))
        for view in [heading, scroll, done] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        contentView = root
        NSLayoutConstraint.activate([
            heading.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            heading.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -12),
            done.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            done.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
        ])
        root.layoutSubtreeIfNeeded()
        text.frame = scroll.contentView.bounds
        defaultButtonCell = done.cell as? NSButtonCell
        initialFirstResponder = text
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
           ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers ?? "") {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc private func finish() { close() }
}
