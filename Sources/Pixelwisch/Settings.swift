import Foundation

/// Wie ein Bereich unkenntlich gemacht wird.
enum Effect: Int, CaseIterable {
    case pixelate = 0
    case blur = 1
    case blackout = 2

    var actionName: String {
        switch self {
        case .pixelate: return "Verpixeln"
        case .blur: return "Weichzeichnen"
        case .blackout: return "Schwärzen"
        }
    }
}

/// Womit man malt.
enum Tool: Int {
    case brush = 0
    case rect = 1
}

/// Einstellungen, die zwischen Starts erhalten bleiben.
final class Settings {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    var effect: Effect {
        get { Effect(rawValue: defaults.integer(forKey: "effect")) ?? .pixelate }
        set { defaults.set(newValue.rawValue, forKey: "effect") }
    }

    var tool: Tool {
        get { Tool(rawValue: defaults.integer(forKey: "tool")) ?? .brush }
        set { defaults.set(newValue.rawValue, forKey: "tool") }
    }

    /// Pinseldurchmesser in Bildschirmpunkten.
    var brushSize: Double {
        get { defaults.object(forKey: "brushSize") as? Double ?? 40 }
        set { defaults.set(newValue, forKey: "brushSize") }
    }

    /// Blockgröße (Verpixeln) bzw. Radius (Weichzeichnen) in Bildpixeln.
    var strength: Double {
        get { defaults.object(forKey: "strength") as? Double ?? 22 }
        set { defaults.set(newValue, forKey: "strength") }
    }

    /// Gewählte Voreinstellungen (Mehrfachauswahl möglich).
    var resizePresetIDs: [String] {
        get {
            let ids = defaults.stringArray(forKey: "resizePresets") ?? [defaults.string(forKey: "resizePreset") ?? "claude"]
            return ids.isEmpty ? ["claude"] : ids
        }
        set { defaults.set(newValue, forKey: "resizePresets") }
    }

    /// Selbst gewählter Zielordner (Pfad).
    var customFolder: String? {
        get { defaults.string(forKey: "customFolder") }
        set { defaults.set(newValue, forKey: "customFolder") }
    }

    /// Ergebnisse in einen Unterordner „Verkleinert“ legen.
    var useSubfolder: Bool {
        get { defaults.bool(forKey: "useSubfolder") }
        set { defaults.set(newValue, forKey: "useSubfolder") }
    }

    var customEdge: Int {
        get { defaults.object(forKey: "customEdge") as? Int ?? 1600 }
        set { defaults.set(newValue, forKey: "customEdge") }
    }

    var customFormat: OutputFormat {
        get { OutputFormat(rawValue: defaults.integer(forKey: "customFormat")) ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: "customFormat") }
    }

    var customQuality: Double {
        get { defaults.object(forKey: "customQuality") as? Double ?? 0.8 }
        set { defaults.set(newValue, forKey: "customQuality") }
    }

    /// 3 = Schreibtisch (Standard), 0 = neben dem Original, 1 = Downloads, 2 = eigener Ordner
    var outputLocation: Int {
        get { defaults.object(forKey: "saveLocation") as? Int ?? 3 }
        set { defaults.set(newValue, forKey: "saveLocation") }
    }

    static var desktop: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    var copyResult: Bool {
        get { defaults.object(forKey: "copyResult") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "copyResult") }
    }

    var welcomeShown: Bool {
        get { defaults.bool(forKey: "welcomeShown") }
        set { defaults.set(newValue, forKey: "welcomeShown") }
    }
}
