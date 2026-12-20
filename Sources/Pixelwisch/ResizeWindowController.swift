import AppKit
import UniformTypeIdentifiers

/// Fläche, auf die man Bilder zieht. Ein Klick öffnet die Dateiauswahl.
final class DropZoneView: NSView {
    var onDrop: (([URL]) -> Void)?
    var onClick: (() -> Void)?
    var text = "" { didSet { needsDisplay = true } }
    private var highlighted = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
        (highlighted ? NSColor.controlAccentColor.withAlphaComponent(0.12) : NSColor.quaternaryLabelColor.withAlphaComponent(0.06)).setFill()
        path.fill()
        path.lineWidth = 2
        path.setLineDash([7, 5], count: 2, phase: 0)
        (highlighted ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor).setStroke()
        path.stroke()

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: para
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let size = s.boundingRect(with: NSSize(width: r.width - 24, height: r.height), options: [.usesLineFragmentOrigin]).size
        s.draw(with: NSRect(x: r.minX + 12, y: r.midY - size.height / 2, width: r.width - 24, height: size.height),
               options: [.usesLineFragmentOrigin])
    }

    override func mouseUp(with event: NSEvent) { onClick?() }

    static func imageURLs(_ info: NSDraggingInfo) -> [URL] {
        let opts: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier]
        ]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: opts) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let ok = !Self.imageURLs(sender).isEmpty
        highlighted = ok
        return ok ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { highlighted = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlighted = false
        let urls = Self.imageURLs(sender)
        guard !urls.isEmpty else { return false }
        onDrop?(urls)
        return true
    }
}

/// Fenster „Bilder verkleinern“.
final class ResizeWindowController: NSWindowController, NSWindowDelegate {
    static let shared = ResizeWindowController()

    var onOpenInEditor: (([URL]) -> Void)?

    private var pending: [URL] = []
    private var results: [ResizeResult] = []
    private var busy = false

    private var presetButtons: [NSButton] = []
    private let dropZone = DropZoneView()
    private let customRow = NSStackView()
    private let edgePopup = NSPopUpButton()
    private let formatPopup = NSPopUpButton()
    private let qualitySlider = NSSlider(value: 0.8, minValue: 0.4, maxValue: 1.0, target: nil, action: nil)
    private let qualityLabel = NSTextField(labelWithString: "")
    private let locationPopup = NSPopUpButton()
    private let copyCheckbox = NSButton(checkboxWithTitle: "Ergebnis in die Zwischenablage", target: nil, action: nil)
    private let goButton = NSButton(title: "Verkleinern", target: nil, action: nil)
    private let editorButton = NSButton(title: "Stattdessen verpixeln …", target: nil, action: nil)
    private let resultsStack = NSStackView()
    private let summaryLabel = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()

    private static let edges = [400, 800, 1080, 1280, 1600, 1920, 2048, 2560, 3840, 0]

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Bilder verkleinern"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentMinSize = NSSize(width: 560, height: 640)
        super.init(window: window)
        window.delegate = self
        buildUI()
        syncControls()
        updateState()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    // MARK: Oberfläche

    private func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        return l
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        // Voreinstellungen
        let grid = NSGridView()
        grid.rowSpacing = 7
        grid.columnSpacing = 10
        for (i, preset) in ResizePreset.all.enumerated() {
            let b = NSButton(radioButtonWithTitle: preset.title, target: self, action: #selector(presetChanged(_:)))
            b.tag = i
            b.font = .systemFont(ofSize: 13, weight: .medium)
            presetButtons.append(b)
            let d = label(preset.detail, size: 11, color: .secondaryLabelColor)
            d.lineBreakMode = .byWordWrapping
            d.maximumNumberOfLines = 2
            d.preferredMaxLayoutWidth = 340
            grid.addRow(with: [b, d])
        }
        grid.column(at: 0).width = 190

        // Eigene Einstellung
        for e in Self.edges { edgePopup.addItem(withTitle: e == 0 ? "Originalgröße" : "\(e) px") }
        edgePopup.target = self
        edgePopup.action = #selector(customChanged(_:))
        formatPopup.addItems(withTitles: ["Automatisch", "JPEG", "PNG"])
        formatPopup.target = self
        formatPopup.action = #selector(customChanged(_:))
        qualitySlider.target = self
        qualitySlider.action = #selector(customChanged(_:))
        qualitySlider.widthAnchor.constraint(equalToConstant: 90).isActive = true
        qualityLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        qualityLabel.textColor = .secondaryLabelColor
        customRow.orientation = .horizontal
        customRow.spacing = 8
        for v in [label("Lange Kante", size: 12), edgePopup, label("Format", size: 12), formatPopup,
                  label("Qualität", size: 12), qualitySlider, qualityLabel] as [NSView] {
            customRow.addArrangedSubview(v)
        }

        // Ablagefläche
        dropZone.translatesAutoresizingMaskIntoConstraints = false
        dropZone.heightAnchor.constraint(equalToConstant: 96).isActive = true
        dropZone.onDrop = { [weak self] urls in self?.add(urls: urls, processImmediately: false) }
        dropZone.onClick = { [weak self] in self?.chooseFiles() }

        // Optionen
        locationPopup.addItems(withTitles: ["neben dem Original", "im Ordner „Downloads“"])
        locationPopup.target = self
        locationPopup.action = #selector(optionsChanged(_:))
        copyCheckbox.target = self
        copyCheckbox.action = #selector(optionsChanged(_:))
        let options = NSStackView(views: [label("Sichern", size: 12), locationPopup, copyCheckbox])
        options.spacing = 8

        // Knöpfe
        goButton.bezelStyle = .rounded
        goButton.keyEquivalent = "\r"
        goButton.target = self
        goButton.action = #selector(go(_:))
        editorButton.bezelStyle = .rounded
        editorButton.target = self
        editorButton.action = #selector(openInEditor(_:))
        editorButton.toolTip = "Die Bilder im Editor öffnen, um Bereiche zu verpixeln"
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        let buttons = NSStackView()
        buttons.addView(editorButton, in: .leading)
        buttons.addView(progress, in: .trailing)
        buttons.addView(goButton, in: .trailing)

        // Ergebnisse
        resultsStack.orientation = .vertical
        resultsStack.alignment = .leading
        resultsStack.spacing = 6
        resultsStack.translatesAutoresizingMaskIntoConstraints = false
        let flipped = FlippedView()
        flipped.translatesAutoresizingMaskIntoConstraints = false
        flipped.addSubview(resultsStack)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.documentView = flipped
        scroll.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            resultsStack.topAnchor.constraint(equalTo: flipped.topAnchor),
            resultsStack.leadingAnchor.constraint(equalTo: flipped.leadingAnchor),
            resultsStack.trailingAnchor.constraint(equalTo: flipped.trailingAnchor),
            resultsStack.bottomAnchor.constraint(equalTo: flipped.bottomAnchor),
            flipped.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 90)
        ])
        summaryLabel.font = .systemFont(ofSize: 12, weight: .semibold)

        let hint = label("Tipp: Bilder aufs Raster-Symbol in der Menüleiste ziehen – dann wird sofort mit der gewählten Einstellung verkleinert.",
                         size: 11, color: .tertiaryLabelColor)
        hint.lineBreakMode = .byWordWrapping
        hint.maximumNumberOfLines = 2
        hint.preferredMaxLayoutWidth = 540

        let main = NSStackView(views: [grid, customRow, dropZone, options, buttons, summaryLabel, scroll, hint])
        main.orientation = .vertical
        main.alignment = .leading
        main.spacing = 14
        main.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 16, right: 20)
        main.setCustomSpacing(8, after: summaryLabel)
        main.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(main)
        NSLayoutConstraint.activate([
            main.topAnchor.constraint(equalTo: content.topAnchor),
            main.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            main.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            main.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            dropZone.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40),
            buttons.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40),
            scroll.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40)
        ])
    }

    private func syncControls() {
        let s = Settings.shared
        let idx = ResizePreset.all.firstIndex { $0.id == s.resizePresetID } ?? 0
        for b in presetButtons { b.state = b.tag == idx ? .on : .off }
        customRow.isHidden = ResizePreset.all[idx].id != "custom"
        edgePopup.selectItem(at: Self.edges.firstIndex(of: s.customEdge) ?? 4)
        formatPopup.selectItem(at: s.customFormat.rawValue)
        qualitySlider.doubleValue = s.customQuality
        qualityLabel.stringValue = "\(Int((s.customQuality * 100).rounded())) %"
        qualitySlider.isEnabled = s.customFormat != .png
        locationPopup.selectItem(at: s.outputLocation)
        copyCheckbox.state = s.copyResult ? .on : .off
    }

    private func updateState() {
        if busy {
            dropZone.text = "Verkleinere …"
        } else if pending.isEmpty {
            dropZone.text = "Bilder hierher ziehen\n(oder klicken zum Auswählen – JPEG, PNG, HEIC, PSD, TIFF …)"
        } else if pending.count == 1 {
            dropZone.text = "Bereit: \(pending[0].lastPathComponent)\nEinstellung wählen und ⏎ drücken"
        } else {
            dropZone.text = "Bereit: \(pending.count) Bilder\nEinstellung wählen und ⏎ drücken"
        }
        goButton.isEnabled = !pending.isEmpty && !busy
        editorButton.isEnabled = !pending.isEmpty && !busy
    }

    // MARK: Aktionen

    @objc private func presetChanged(_ sender: NSButton) {
        Settings.shared.resizePresetID = ResizePreset.all[sender.tag].id
        syncControls()
    }

    @objc private func customChanged(_ sender: Any?) {
        let s = Settings.shared
        s.customEdge = Self.edges[max(0, edgePopup.indexOfSelectedItem)]
        s.customFormat = OutputFormat(rawValue: formatPopup.indexOfSelectedItem) ?? .auto
        s.customQuality = (qualitySlider.doubleValue * 20).rounded() / 20
        syncControls()
    }

    @objc private func optionsChanged(_ sender: Any?) {
        Settings.shared.outputLocation = locationPopup.indexOfSelectedItem
        Settings.shared.copyResult = copyCheckbox.state == .on
    }

    @objc private func go(_ sender: Any?) { run() }

    @objc private func openInEditor(_ sender: Any?) {
        let urls = pending
        pending = []
        updateState()
        onOpenInEditor?(urls)
    }

    private func chooseFiles() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK { self?.add(urls: panel.urls, processImmediately: false) }
        }
    }

    // MARK: Verarbeiten

    func present() {
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func add(urls: [URL], processImmediately: Bool) {
        guard !busy else { NSSound.beep(); return }
        pending = urls
        present()
        updateState()
        if processImmediately { run() }
    }

    private func run() {
        guard !pending.isEmpty, !busy else { return }
        let urls = pending
        let preset = ResizePreset.byID(Settings.shared.resizePresetID)
        pending = []
        busy = true
        progress.startAnimation(nil)
        updateState()

        DispatchQueue.global(qos: .userInitiated).async {
            var done: [ResizeResult] = []
            var errors: [String] = []
            for url in urls {
                do { done.append(try Resizer.processFile(url, preset: preset)) } catch { errors.append(error.localizedDescription) }
            }
            DispatchQueue.main.async { self.finish(done, errors: errors, preset: preset) }
        }
    }

    private func finish(_ done: [ResizeResult], errors: [String], preset: ResizePreset) {
        busy = false
        progress.stopAnimation(nil)
        updateState()
        results = done

        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, r) in done.enumerated() { resultsStack.addArrangedSubview(row(for: r, index: i)) }
        for e in errors { resultsStack.addArrangedSubview(label("⚠︎ " + e, size: 12, color: .systemRed)) }

        let before = done.reduce(0) { $0 + $1.originalBytes }
        let after = done.reduce(0) { $0 + $1.bytes }
        var summary = "\(preset.title): \(done.count) \(done.count == 1 ? "Bild" : "Bilder") fertig"
        if before > 0 {
            let saved = max(0, Int((1 - Double(after) / Double(before)) * 100))
            summary += " · \(Resizer.bytesText(before)) → \(Resizer.bytesText(after)) (−\(saved) %)"
        }

        if Settings.shared.copyResult, !done.isEmpty {
            if done.count == 1 {
                Resizer.copyToClipboard(data: done[0].data, type: done[0].type, fileURL: done[0].output)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects(done.map { $0.output as NSURL })
            }
            summary += " · kopiert ✓"
        }
        summaryLabel.stringValue = done.isEmpty ? "" : summary
    }

    private func row(for r: ResizeResult, index: Int) -> NSView {
        let name = label(r.output.lastPathComponent, size: 12, weight: .medium)
        name.lineBreakMode = .byTruncatingMiddle
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let info = label("\(r.originalWidth)×\(r.originalHeight) → \(r.width)×\(r.height) px · "
                         + "\(Resizer.bytesText(r.originalBytes)) → \(Resizer.bytesText(r.bytes))",
                         size: 11, color: .secondaryLabelColor)
        let text = NSStackView(views: [name, info])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1

        let show = NSButton(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Im Finder zeigen") ?? NSImage(),
                            target: self, action: #selector(showInFinder(_:)))
        show.tag = index
        show.bezelStyle = .inline
        show.toolTip = "Im Finder zeigen"
        let copy = NSButton(image: NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Kopieren") ?? NSImage(),
                            target: self, action: #selector(copyResult(_:)))
        copy.tag = index
        copy.bezelStyle = .inline
        copy.toolTip = "In die Zwischenablage kopieren"

        let row = NSStackView(views: [text, copy, show])
        row.spacing = 8
        return row
    }

    @objc private func showInFinder(_ sender: NSButton) {
        guard results.indices.contains(sender.tag) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([results[sender.tag].output])
    }

    @objc private func copyResult(_ sender: NSButton) {
        guard results.indices.contains(sender.tag) else { return }
        let r = results[sender.tag]
        Resizer.copyToClipboard(data: r.data, type: r.type, fileURL: r.output)
        summaryLabel.stringValue = "\(r.output.lastPathComponent) kopiert ✓"
    }
}

/// Damit die Ergebnisliste oben beginnt.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
