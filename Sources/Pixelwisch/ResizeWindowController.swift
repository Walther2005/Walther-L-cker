import AppKit
import UniformTypeIdentifiers

/// Fläche, auf die man Bilder zieht. Zeigt Vorschauen der Originale. Ein Klick öffnet die Dateiauswahl.
final class DropZoneView: NSView {
    struct Preview {
        let image: NSImage?
        let name: String
        let info: String
    }

    var onDrop: (([URL]) -> Void)?
    var onClick: (() -> Void)?
    var text = "" { didSet { needsDisplay = true } }
    var previews: [Preview] = [] { didSet { needsDisplay = true } }
    private var highlighted = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    private func drawText(_ string: String, in rect: NSRect, size: CGFloat, weight: NSFont.Weight,
                          color: NSColor, lines: Int = 3) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = lines == 1 ? .byTruncatingMiddle : .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
            .paragraphStyle: para
        ]
        let s = NSAttributedString(string: string, attributes: attrs)
        let h = min(rect.height, s.boundingRect(with: NSSize(width: rect.width, height: rect.height),
                                                options: [.usesLineFragmentOrigin]).height)
        s.draw(with: NSRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h),
               options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
        (highlighted ? NSColor.systemOrange.withAlphaComponent(0.14) : NSColor.quaternaryLabelColor.withAlphaComponent(0.06)).setFill()
        path.fill()
        path.lineWidth = 2
        path.setLineDash([7, 5], count: 2, phase: 0)
        (highlighted ? NSColor.systemOrange : NSColor.tertiaryLabelColor).setStroke()
        path.stroke()

        guard !previews.isEmpty else {
            drawText(text, in: r.insetBy(dx: 16, dy: 10), size: 13, weight: .medium, color: .secondaryLabelColor)
            return
        }

        // Vorschauen nebeneinander, Bildunterschrift mit Größe und Format.
        let maxShown = 5
        let shown = Array(previews.prefix(maxShown))
        let extra = previews.count - shown.count
        let slots = shown.count + (extra > 0 ? 1 : 0)
        let inner = r.insetBy(dx: 14, dy: 12)
        let gap: CGFloat = 12
        let cellW = min(shown.count == 1 ? 360 : 200, (inner.width - gap * CGFloat(slots - 1)) / CGFloat(slots))
        let totalW = cellW * CGFloat(slots) + gap * CGFloat(slots - 1)
        var x = inner.midX - totalW / 2
        let captionH: CGFloat = 32

        for p in shown {
            let imageArea = NSRect(x: x, y: inner.minY + captionH, width: cellW, height: inner.height - captionH)
            if let img = p.image, img.size.width > 0, img.size.height > 0 {
                let s = min(imageArea.width / img.size.width, imageArea.height / img.size.height)
                let w = img.size.width * s, h = img.size.height * s
                let ir = NSRect(x: imageArea.midX - w / 2, y: imageArea.minY + (imageArea.height - h) / 2, width: w, height: h)
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
                shadow.shadowBlurRadius = 6
                shadow.shadowOffset = NSSize(width: 0, height: -2)
                shadow.set()
                img.draw(in: ir)
                NSGraphicsContext.restoreGraphicsState()
            } else {
                drawText("Keine Vorschau", in: imageArea, size: 11, weight: .regular, color: .tertiaryLabelColor)
            }
            drawText(p.name, in: NSRect(x: x, y: inner.minY + 15, width: cellW, height: 16),
                     size: 11, weight: .semibold, color: .labelColor, lines: 1)
            drawText(p.info, in: NSRect(x: x, y: inner.minY, width: cellW, height: 15),
                     size: 10.5, weight: .regular, color: .secondaryLabelColor, lines: 1)
            x += cellW + gap
        }
        if extra > 0 {
            drawText("+ \(extra) weitere", in: NSRect(x: x, y: inner.minY, width: cellW, height: inner.height),
                     size: 13, weight: .semibold, color: .secondaryLabelColor)
        }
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

/// Eine Voreinstellung als Kachel. Gewählt = orange hinterlegt mit Häkchen.
final class PresetCard: NSView {
    let index: Int
    var onClick: ((Int) -> Void)?
    var selected = false { didSet { refresh() } }

    private let check = NSImageView()
    private let titleLabel: NSTextField
    private let detailLabel: NSTextField

    init(index: Int, preset: ResizePreset) {
        self.index = index
        titleLabel = NSTextField(labelWithString: preset.title)
        detailLabel = NSTextField(wrappingLabelWithString: preset.detail)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9
        toolTip = preset.detail

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.maximumNumberOfLines = 2
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.cell?.truncatesLastVisibleLine = true
        detailLabel.preferredMaxLayoutWidth = 228
        detailLabel.isSelectable = false
        check.imageScaling = .scaleProportionallyUpOrDown

        for v in [check, titleLabel, detailLabel] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            check.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            check.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            check.widthAnchor.constraint(equalToConstant: 17),
            check.heightAnchor.constraint(equalToConstant: 17),
            titleLabel.leadingAnchor.constraint(equalTo: check.trailingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
            titleLabel.centerYAnchor.constraint(equalTo: check.centerYAnchor),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            detailLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
            heightAnchor.constraint(equalToConstant: 62),
            widthAnchor.constraint(equalToConstant: 280)
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        let name = selected ? "checkmark.circle.fill" : "circle"
        check.image = NSImage(systemSymbolName: name, accessibilityDescription: selected ? "gewählt" : "nicht gewählt")
        check.contentTintColor = selected ? .systemOrange : .tertiaryLabelColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (selected ? NSColor.systemOrange.withAlphaComponent(0.17)
                                               : NSColor.quaternaryLabelColor.withAlphaComponent(0.05)).cgColor
            layer?.borderColor = (selected ? NSColor.systemOrange : NSColor.separatorColor).cgColor
        }
        layer?.borderWidth = selected ? 2 : 1
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Klicks auf Titel und Beschreibung zählen für die ganze Kachel.
        frame.contains(point) ? self : nil
    }

    override func mouseUp(with event: NSEvent) { onClick?(index) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Fenster „Bilder verkleinern“.
final class ResizeWindowController: NSWindowController, NSWindowDelegate {
    static let shared = ResizeWindowController()

    var onOpenInEditor: (([URL]) -> Void)?

    private var pending: [URL] = []
    private var results: [ResizeResult] = []
    private var busy = false

    private var cards: [PresetCard] = []
    private let dropZone = DropZoneView()
    private let customRow = NSStackView()
    private let edgePopup = NSPopUpButton()
    private let formatPopup = NSPopUpButton()
    private let qualitySlider = NSSlider(value: 0.8, minValue: 0.4, maxValue: 1.0, target: nil, action: nil)
    private let qualityLabel = NSTextField(labelWithString: "")
    private let locationPopup = NSPopUpButton()
    private let subfolderCheckbox = NSButton(checkboxWithTitle: "in neuen Unterordner „\(Resizer.subfolderName)“", target: nil, action: nil)
    private let copyCheckbox = NSButton(checkboxWithTitle: "Ergebnis gleich in die Zwischenablage", target: nil, action: nil)
    private let goButton = NSButton(title: "Verkleinern", target: nil, action: nil)
    private let editorButton = NSButton(title: "Stattdessen verpixeln …", target: nil, action: nil)
    private let resultsStack = NSStackView()
    private let summaryLabel = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()

    private static let edges = [400, 800, 1080, 1280, 1600, 1920, 2048, 2560, 3840, 0]
    private static let otherFolderTag = 99

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 860),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Bilder verkleinern"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentMinSize = NSSize(width: 620, height: 760)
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

        // Ablagefläche mit Vorschau der Originale
        dropZone.translatesAutoresizingMaskIntoConstraints = false
        dropZone.heightAnchor.constraint(equalToConstant: 190).isActive = true
        dropZone.onDrop = { [weak self] urls in self?.add(urls: urls, processImmediately: false) }
        dropZone.onClick = { [weak self] in self?.chooseFiles() }

        // Voreinstellungen als Kacheln, zwei Spalten
        let heading = label("Verkleinern für … (mehrere gleichzeitig möglich)", size: 12, weight: .semibold, color: .secondaryLabelColor)
        let grid = NSGridView()
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        var row: [NSView] = []
        for (i, preset) in ResizePreset.all.enumerated() {
            let card = PresetCard(index: i, preset: preset)
            card.onClick = { [weak self] idx in self?.toggle(idx) }
            cards.append(card)
            row.append(card)
            if row.count == 2 { grid.addRow(with: row); row = [] }
        }
        if !row.isEmpty { grid.addRow(with: row + [NSGridCell.emptyContentView]) }

        // Eigene Einstellung
        for e in Self.edges { edgePopup.addItem(withTitle: e == 0 ? "Originalgröße" : "\(e) px") }
        edgePopup.target = self
        edgePopup.action = #selector(customChanged(_:))
        for f in OutputFormat.available {
            formatPopup.addItem(withTitle: f.title)
            formatPopup.lastItem?.tag = f.rawValue
        }
        formatPopup.target = self
        formatPopup.action = #selector(customChanged(_:))
        qualitySlider.target = self
        qualitySlider.action = #selector(customChanged(_:))
        qualitySlider.widthAnchor.constraint(equalToConstant: 90).isActive = true
        qualityLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        qualityLabel.textColor = .secondaryLabelColor
        customRow.orientation = .horizontal
        customRow.spacing = 8
        for v in [label("Eigene:", size: 12, weight: .semibold), label("Lange Kante", size: 12), edgePopup,
                  label("Format", size: 12), formatPopup, label("Qualität", size: 12), qualitySlider, qualityLabel] as [NSView] {
            customRow.addArrangedSubview(v)
        }

        // Sichern: Ort + Unterordner, dann Zwischenablage
        locationPopup.target = self
        locationPopup.action = #selector(locationChanged(_:))
        subfolderCheckbox.target = self
        subfolderCheckbox.action = #selector(optionsChanged(_:))
        subfolderCheckbox.toolTip = "Legt im Zielordner einen Ordner „\(Resizer.subfolderName)“ an und sichert die neuen Bilder dort hinein"
        copyCheckbox.target = self
        copyCheckbox.action = #selector(optionsChanged(_:))
        let saveRow = NSStackView(views: [label("Sichern", size: 12, weight: .semibold), locationPopup, subfolderCheckbox])
        saveRow.spacing = 10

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
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 70)
        ])
        summaryLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        summaryLabel.lineBreakMode = .byTruncatingTail

        let hint = label("Tipp: Bilder aufs Raster-Symbol in der Menüleiste ziehen – dann wird sofort mit der gewählten Einstellung verkleinert.",
                         size: 11, color: .tertiaryLabelColor)
        hint.lineBreakMode = .byWordWrapping
        hint.maximumNumberOfLines = 2
        hint.preferredMaxLayoutWidth = 580

        let main = NSStackView(views: [dropZone, heading, grid, customRow, saveRow, copyCheckbox, buttons, summaryLabel, scroll, hint])
        main.orientation = .vertical
        main.alignment = .leading
        main.spacing = 12
        main.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 14, right: 20)
        main.setCustomSpacing(6, after: heading)
        main.setCustomSpacing(6, after: saveRow)
        main.setCustomSpacing(6, after: summaryLabel)
        main.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(main)
        NSLayoutConstraint.activate([
            main.topAnchor.constraint(equalTo: content.topAnchor),
            main.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            main.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            main.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            dropZone.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40),
            buttons.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40),
            scroll.widthAnchor.constraint(equalTo: main.widthAnchor, constant: -40),
            summaryLabel.widthAnchor.constraint(lessThanOrEqualTo: main.widthAnchor, constant: -40)
        ])
    }

    private var selectedPresets: [ResizePreset] {
        let ids = Settings.shared.resizePresetIDs
        return ResizePreset.all.filter { ids.contains($0.id) }.map { ResizePreset.byID($0.id) }
    }

    private func rebuildLocationMenu() {
        let s = Settings.shared
        locationPopup.removeAllItems()
        locationPopup.addItem(withTitle: "auf dem Schreibtisch")
        locationPopup.lastItem?.tag = 3
        let desk = NSWorkspace.shared.icon(forFile: Settings.desktop.path)
        desk.size = NSSize(width: 16, height: 16)
        locationPopup.lastItem?.image = desk
        locationPopup.addItem(withTitle: "neben dem Original")
        locationPopup.lastItem?.tag = 0
        locationPopup.addItem(withTitle: "im Ordner „Downloads“")
        locationPopup.lastItem?.tag = 1
        if let path = s.customFolder {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            locationPopup.addItem(withTitle: "in „\(url.lastPathComponent)“")
            locationPopup.lastItem?.tag = 2
            locationPopup.lastItem?.toolTip = path
            let icon = NSWorkspace.shared.icon(forFile: path)
            icon.size = NSSize(width: 16, height: 16)
            locationPopup.lastItem?.image = icon
        }
        locationPopup.menu?.addItem(.separator())
        locationPopup.addItem(withTitle: "Anderer Ordner …")
        locationPopup.lastItem?.tag = Self.otherFolderTag
        let current = (s.outputLocation == 2 && s.customFolder == nil) ? 3 : s.outputLocation
        locationPopup.selectItem(withTag: current)
        locationPopup.toolTip = current == 2 ? s.customFolder : nil
    }

    private func syncControls() {
        let s = Settings.shared
        let ids = s.resizePresetIDs
        for card in cards { card.selected = ids.contains(ResizePreset.all[card.index].id) }
        customRow.isHidden = !ids.contains("custom")
        edgePopup.selectItem(at: Self.edges.firstIndex(of: s.customEdge) ?? 4)
        if !formatPopup.selectItem(withTag: s.customFormat.rawValue) { formatPopup.selectItem(withTag: 0) }
        qualitySlider.doubleValue = s.customQuality
        qualityLabel.stringValue = "\(Int((s.customQuality * 100).rounded())) %"
        qualitySlider.isEnabled = s.customFormat.isLossy || s.customFormat == .auto
        rebuildLocationMenu()
        subfolderCheckbox.state = s.useSubfolder ? .on : .off
        copyCheckbox.state = s.copyResult ? .on : .off
        updateState()
    }

    private func updateState() {
        if busy {
            dropZone.text = "Verkleinere …"
        } else if pending.isEmpty {
            dropZone.text = "Bilder hierher ziehen\n(oder klicken zum Auswählen – JPEG, PNG, HEIC, PSD, TIFF …)"
        }
        let files = pending.count * selectedPresets.count
        goButton.title = files > 1 ? "Verkleinern (\(files) Dateien)" : "Verkleinern"
        goButton.isEnabled = !pending.isEmpty && !busy
        editorButton.isEnabled = !pending.isEmpty && !busy
    }

    private var previewURLs: [URL] = []

    private func loadPreviews(for urls: [URL]) {
        previewURLs = urls
        dropZone.previews = urls.map { DropZoneView.Preview(image: nil, name: $0.lastPathComponent, info: "…") }
        DispatchQueue.global(qos: .userInitiated).async {
            let previews = urls.prefix(6).map { url -> DropZoneView.Preview in
                let (img, info) = Resizer.preview(of: url)
                return DropZoneView.Preview(image: img, name: url.lastPathComponent, info: info)
            }
            DispatchQueue.main.async {
                guard self.previewURLs == urls else { return }
                let rest = urls.dropFirst(previews.count).map { DropZoneView.Preview(image: nil, name: $0.lastPathComponent, info: "") }
                self.dropZone.previews = previews + rest
            }
        }
    }

    // MARK: Aktionen

    private func toggle(_ index: Int) {
        let id = ResizePreset.all[index].id
        var ids = Settings.shared.resizePresetIDs
        if let pos = ids.firstIndex(of: id) {
            guard ids.count > 1 else { NSSound.beep(); return } // eine bleibt immer gewählt
            ids.remove(at: pos)
        } else {
            ids.append(id)
        }
        Settings.shared.resizePresetIDs = ids
        syncControls()
    }

    @objc private func customChanged(_ sender: Any?) {
        let s = Settings.shared
        s.customEdge = Self.edges[max(0, edgePopup.indexOfSelectedItem)]
        s.customFormat = OutputFormat(rawValue: formatPopup.selectedTag()) ?? .auto
        s.customQuality = (qualitySlider.doubleValue * 20).rounded() / 20
        syncControls()
    }

    @objc private func locationChanged(_ sender: NSPopUpButton) {
        let tag = sender.selectedTag()
        guard tag == Self.otherFolderTag else {
            Settings.shared.outputLocation = tag
            syncControls()
            return
        }
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Diesen Ordner nehmen"
        panel.message = "Wohin sollen die verkleinerten Bilder?"
        panel.directoryURL = Settings.shared.customFolder.map { URL(fileURLWithPath: $0) } ?? Settings.desktop
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = panel.url {
                Settings.shared.customFolder = url.path
                Settings.shared.outputLocation = 2
            }
            self?.syncControls()
        }
    }

    @objc private func optionsChanged(_ sender: Any?) {
        Settings.shared.useSubfolder = subfolderCheckbox.state == .on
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
        guard let window, !busy else { return }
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
        loadPreviews(for: urls)
        summaryLabel.stringValue = processImmediately ? "" : "Einstellung wählen und ⏎ drücken"
        updateState()
        if processImmediately { run() }
    }

    private func run() {
        guard !pending.isEmpty, !busy else { return }
        let urls = pending
        let presets = selectedPresets
        busy = true
        progress.startAnimation(nil)
        updateState()

        DispatchQueue.global(qos: .userInitiated).async {
            var done: [ResizeResult] = []
            var errors: [String] = []
            for url in urls {
                do { done += try Resizer.processFile(url, presets: presets) } catch { errors.append(error.localizedDescription) }
            }
            DispatchQueue.main.async { self.finish(done, errors: errors, presets: presets) }
        }
    }

    private func finish(_ done: [ResizeResult], errors: [String], presets: [ResizePreset]) {
        busy = false
        pending = []
        progress.stopAnimation(nil)
        updateState()
        results = done

        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, r) in done.enumerated() { resultsStack.addArrangedSubview(row(for: r, index: i)) }
        for e in errors { resultsStack.addArrangedSubview(label("⚠︎ " + e, size: 12, color: .systemRed)) }

        var summary = "\(done.count) \(done.count == 1 ? "Datei" : "Dateien") fertig"
        if presets.count == 1 { summary = presets[0].title + ": " + summary }
        let sources = Set(done.map(\.source))
        if sources.count == done.count {
            let before = done.reduce(0) { $0 + $1.originalBytes }
            let after = done.reduce(0) { $0 + $1.bytes }
            if before > 0 {
                let saved = max(0, Int((1 - Double(after) / Double(before)) * 100))
                summary += " · \(Resizer.bytesText(before)) → \(Resizer.bytesText(after)) (−\(saved) %)"
            }
        }
        if let first = done.first {
            summary += " · in „\(first.output.deletingLastPathComponent().lastPathComponent)“"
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
        let thumb = NSImageView()
        thumb.image = NSImage(data: r.data)
        thumb.imageScaling = .scaleProportionallyUpOrDown
        thumb.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            thumb.widthAnchor.constraint(equalToConstant: 40),
            thumb.heightAnchor.constraint(equalToConstant: 30)
        ])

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

        let row = NSStackView(views: [thumb, text, copy, show])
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
