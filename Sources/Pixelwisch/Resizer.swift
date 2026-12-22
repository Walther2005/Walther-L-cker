import AppKit
import ImageIO
import UniformTypeIdentifiers

enum OutputFormat: Int, CaseIterable {
    case auto = 0, jpeg = 1, png = 2, heic = 3, tiff = 4, webp = 5

    var title: String {
        switch self {
        case .auto: return "Automatisch"
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        case .webp: return "WebP"
        }
    }

    var type: UTType? {
        switch self {
        case .auto: return nil
        case .jpeg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .tiff: return .tiff
        case .webp: return UTType("org.webmproject.webp")
        }
    }

    var isLossy: Bool { self == .jpeg || self == .heic || self == .webp }

    /// Formate, die dieser Mac schreiben kann (WebP z. B. erst ab neueren macOS-Versionen).
    static var available: [OutputFormat] {
        let writable = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        return allCases.filter { f in
            guard let t = f.type else { return true }
            return writable.contains(t.identifier)
        }
    }
}

/// Eine Voreinstellung zum Verkleinern.
struct ResizePreset {
    let id: String
    let title: String
    let detail: String
    /// Wird an den Dateinamen gehängt: „Foto (Claude).jpg“
    let suffix: String
    var maxEdge: Int?
    var maxWidth: Int?
    /// Bild-Tokens nach Claudes Rechnung: ⌈b/28⌉ · ⌈h/28⌉
    var maxTokens: Int?
    var format: OutputFormat
    var quality: Double
    var maxBytes: Int?

    static let all: [ResizePreset] = [
        ResizePreset(id: "claude", title: "Für Claude",
                     detail: "Volle Schärfe, die Claude nutzen kann: bis 2576 px, ≈ 3,7 MP, unter 5 MB",
                     suffix: "Claude", maxEdge: 2576, maxTokens: 4784, format: .auto, quality: 0.9, maxBytes: 4_800_000),
        ResizePreset(id: "claude-small", title: "Für Claude – sparsam",
                     detail: "Spart Tokens: bis 1568 px, ≈ 1,2 MP – reicht für die meisten Screenshots",
                     suffix: "Claude klein", maxEdge: 1568, maxTokens: 1568, format: .auto, quality: 0.85, maxBytes: 4_800_000),
        ResizePreset(id: "mail", title: "Für Mail",
                     detail: "1600 px, JPEG, höchstens 1 MB",
                     suffix: "Mail", maxEdge: 1600, format: .jpeg, quality: 0.75, maxBytes: 1_000_000),
        ResizePreset(id: "web", title: "Für Web",
                     detail: "1920 px, JPEG, höchstens 600 KB – Blog, CMS, Artikelbilder",
                     suffix: "Web", maxEdge: 1920, format: .jpeg, quality: 0.8, maxBytes: 600_000),
        ResizePreset(id: "webdesign", title: "Für Webdesign (Retina)",
                     detail: "2560 px, JPEG hohe Qualität – Titelbilder, Hero-Bereiche",
                     suffix: "Webdesign", maxEdge: 2560, format: .jpeg, quality: 0.85, maxBytes: 1_500_000),
        ResizePreset(id: "social", title: "Für Social Media",
                     detail: "1080 px breit, JPEG – Instagram, LinkedIn, Facebook",
                     suffix: "Social", maxWidth: 1080, format: .jpeg, quality: 0.85),
        ResizePreset(id: "thumb", title: "Vorschaubild",
                     detail: "400 px, JPEG – Miniaturen, Listen, Teaser",
                     suffix: "Vorschau", maxEdge: 400, format: .jpeg, quality: 0.8),
        ResizePreset(id: "png", title: "Nur als PNG",
                     detail: "Originalgröße, verlustfrei – z. B. PSD oder HEIC umwandeln",
                     suffix: "PNG", format: .png, quality: 1),
        ResizePreset(id: "jpeg", title: "Nur als JPEG",
                     detail: "Originalgröße, JPEG 90 % – meist viel kleiner als PNG oder PSD",
                     suffix: "JPEG", format: .jpeg, quality: 0.9),
        ResizePreset(id: "heic", title: "Nur als HEIC",
                     detail: "Originalgröße, Apple-Format – halb so groß wie JPEG bei gleicher Qualität",
                     suffix: "HEIC", format: .heic, quality: 0.8),
        ResizePreset(id: "custom", title: "Eigene Einstellung",
                     detail: "Kantenlänge, Format und Qualität selbst wählen",
                     suffix: "verkleinert", format: .auto, quality: 0.8)
    ]

    static func byID(_ id: String) -> ResizePreset {
        var p = all.first { $0.id == id } ?? all[0]
        if p.id == "custom" {
            let s = Settings.shared
            p.maxEdge = s.customEdge > 0 ? s.customEdge : nil
            p.format = s.customFormat
            p.quality = s.customQuality
        }
        return p
    }
}

struct ResizeOutput {
    let data: Data
    let type: UTType
    let width: Int
    let height: Int
}

struct ResizeResult {
    let source: URL
    let output: URL
    let width: Int
    let height: Int
    let originalWidth: Int
    let originalHeight: Int
    let bytes: Int
    let originalBytes: Int
    let data: Data
    let type: UTType
}

enum ResizeError: LocalizedError {
    case unreadable(String), encodeFailed(String)
    var errorDescription: String? {
        switch self {
        case .unreadable(let n): return "\(n): Bild konnte nicht gelesen werden."
        case .encodeFailed(let n): return "\(n): Bild konnte nicht gespeichert werden."
        }
    }
}

enum Resizer {
    static func tokens(_ w: Int, _ h: Int) -> Int {
        Int(ceil(Double(w) / 28)) * Int(ceil(Double(h) / 28))
    }

    /// Größte Zielgröße, die alle Grenzen der Voreinstellung einhält – nie größer als das Original.
    static func targetSize(width w: Int, height h: Int, preset: ResizePreset) -> (Int, Int) {
        var s = 1.0
        if let e = preset.maxEdge { s = min(s, Double(e) / Double(max(w, h))) }
        if let mw = preset.maxWidth { s = min(s, Double(mw) / Double(w)) }
        func size(_ s: Double) -> (Int, Int) {
            (max(1, Int((Double(w) * s).rounded(.down))), max(1, Int((Double(h) * s).rounded(.down))))
        }
        if let t = preset.maxTokens {
            while s > 0.01 {
                let (a, b) = size(s)
                if tokens(a, b) <= t { break }
                s *= 0.995
            }
        }
        return size(s)
    }

    /// Zeichnet in sRGB um (Web-Standard). Ohne Metadaten – GPS-Daten u. Ä. fallen dabei weg.
    static func render(_ image: CGImage, width: Int, height: Int, background: CGColor?) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        if let background {
            ctx.setFillColor(background)
            ctx.fill(rect)
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: rect)
        return ctx.makeImage()
    }

    static func hasTransparency(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        // Kleine Probe statt jedes Pixel: auf 256 px verkleinern und Alpha prüfen.
        let w = min(image.width, 256), h = max(1, image.height * w / max(image.width, 1))
        var buffer = [UInt8](repeating: 255, count: w * h * 4)
        let ok: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return true }
        return stride(from: 3, to: buffer.count, by: 4).contains { buffer[$0] < 250 }
    }

    static func encode(_ image: CGImage, type: UTType, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        var props: [CFString: Any] = [kCGImagePropertyDPIWidth: 72, kCGImagePropertyDPIHeight: 72]
        if type != .png && type != .tiff { props[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// Verkleinert ein Bild nach Voreinstellung. `preferPNG`: Quelle ist Screenshot/Grafik.
    static func process(_ image: CGImage, preferPNG: Bool, preset: ResizePreset) -> ResizeOutput? {
        let transparent = hasTransparency(image)
        var format: OutputFormat = preset.format
        if format == .auto { format = (transparent || preferPNG) ? .png : .jpeg }
        if format.type == nil { format = .png }
        var quality = preset.quality
        var (w, h) = targetSize(width: image.width, height: image.height, preset: preset)
        var last: ResizeOutput?

        for _ in 0..<14 {
            let type = format.type ?? .png
            guard let rendered = render(image, width: w, height: h,
                                        background: format == .jpeg ? CGColor(gray: 1, alpha: 1) : nil),
                  let data = encode(rendered, type: type, quality: quality) else { return last }
            last = ResizeOutput(data: data, type: type, width: w, height: h)
            guard let limit = preset.maxBytes, data.count > limit else { return last }

            // Zu groß: erst Format, dann Qualität, dann Abmessungen reduzieren.
            if format == .png && !transparent && preset.format == .auto {
                format = .jpeg
                quality = 0.9
            } else if format.isLossy && quality > 0.6 {
                quality -= 0.08
            } else {
                w = max(1, Int(Double(w) * 0.85))
                h = max(1, Int(Double(h) * 0.85))
            }
        }
        return last
    }

    static let subfolderName = "Verkleinert"

    static func fileExtension(for type: UTType) -> String {
        switch type {
        case .jpeg: return "jpg"
        case .tiff: return "tif"
        default: return type.preferredFilenameExtension ?? "png"
        }
    }

    /// Zielordner nach den Einstellungen – legt den Unterordner bei Bedarf an.
    static func outputFolder(for source: URL) -> URL {
        let fm = FileManager.default
        let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fm.homeDirectoryForCurrentUser
        let desktop = Settings.desktop
        let s = Settings.shared
        var folder: URL
        switch s.outputLocation {
        case 0:
            folder = source.deletingLastPathComponent()
            let temp = fm.temporaryDirectory.standardizedFileURL.path
            if folder.standardizedFileURL.path.hasPrefix(temp) || !fm.isWritableFile(atPath: folder.path) {
                folder = desktop
            }
        case 1:
            folder = downloads
        case 2:
            if let path = s.customFolder, fm.isWritableFile(atPath: path) {
                folder = URL(fileURLWithPath: path, isDirectory: true)
            } else {
                folder = desktop
            }
        default:
            folder = desktop
        }
        if s.useSubfolder {
            let sub = folder.appendingPathComponent(subfolderName, isDirectory: true)
            if (try? fm.createDirectory(at: sub, withIntermediateDirectories: true)) != nil { folder = sub }
        }
        return folder
    }

    static func uniqueURL(folder: URL, base: String, ext: String) -> URL {
        var url = folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) \(n).\(ext)")
            n += 1
        }
        return url
    }

    /// Ein Bild einmal laden und für jede gewählte Voreinstellung eine Datei schreiben.
    static func processFile(_ url: URL, presets: [ResizePreset]) throws -> [ResizeResult] {
        let name = url.lastPathComponent
        guard let image = ImageFiles.load(url: url)?.0 else { throw ResizeError.unreadable(name) }
        let srcType = UTType(filenameExtension: url.pathExtension.lowercased())
        let preferPNG = [UTType.png, .gif, .tiff, .bmp].contains { srcType?.conforms(to: $0) == true }
        let originalBytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let folder = outputFolder(for: url)

        return try presets.map { preset in
            guard let out = process(image, preferPNG: preferPNG, preset: preset) else { throw ResizeError.encodeFailed(name) }
            let base = url.deletingPathExtension().lastPathComponent + " (\(preset.suffix))"
            let dest = uniqueURL(folder: folder, base: base, ext: fileExtension(for: out.type))
            do { try out.data.write(to: dest) } catch { throw ResizeError.encodeFailed(name) }
            return ResizeResult(source: url, output: dest, width: out.width, height: out.height,
                                originalWidth: image.width, originalHeight: image.height,
                                bytes: out.data.count, originalBytes: originalBytes, data: out.data, type: out.type)
        }
    }

    /// Kleine Vorschau plus Eckdaten, ohne das ganze Bild zu laden.
    static func preview(of url: URL) -> (NSImage?, String) {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return (nil, bytesText(bytes)) }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        var w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        var h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        if let o = props[kCGImagePropertyOrientation] as? UInt32, o >= 5 { swap(&w, &h) }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 600
        ]
        let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
            .map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        let ext = url.pathExtension.uppercased()
        return (thumb, "\(w)×\(h) px · \(ext) · \(bytesText(bytes))")
    }

    static func bytesText(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    /// Ergebnis in die Zwischenablage: als Datei (Finder, Mail) und als Bild (Browser, Claude, Chat-Apps).
    static func copyToClipboard(data: Data, type: UTType, fileURL: URL?) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        if let fileURL { item.setString(fileURL.absoluteString, forType: .fileURL) }
        if type == .png {
            item.setData(data, forType: .png)
        } else {
            item.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
            if let img = NSBitmapImageRep(data: data), let png = img.representation(using: .png, properties: [:]) {
                item.setData(png, forType: .png)
            }
        }
        pb.writeObjects([item])
    }
}
