import Foundation

/// Los perfiles de cada monitor (`monitors/<monitor>.ini`, `.json` y `.last`): crearlos para un monitor nuevo y pasarlos
/// del identificador antiguo (un número que macOS puede reasignar) al estable.
public enum MonitorFiles {
    /// Texto de `monitors/<monitor>.ini`, con el mismo formato que escribe el panel (writeMonitorFiles).
    public static func text(id: String, width: Int, height: Int, active: String, profiles: [Profile]) -> String {
        var lines = ["[General]", "Profile=\(active)", "", "[Monitor]", "Width=\(width)", "Height=\(height)", "Id=\(id)"]
        for p in profiles {
            lines += ["", "[Profile.\(p.name)]"]
            for key in ["A", "B", "C", "D", "E", "F"] {
                guard let z = p.zones[key] else { continue }
                lines.append("\(key)=\(z.x),\(z.y),\(z.w),\(z.h)")
            }
            if p.gameZone != "auto" { lines.append("GameZone=\(p.gameZone)") }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Crea el conjunto de un monitor que aún no lo tiene, con una copia de los perfiles del principal (las zonas se escalan
    /// solas a su tamaño). Devuelve true si lo ha creado.
    @discardableResult
    public static func provision(id: String, from main: Config, active: String, in dir: URL = Paths.monitorsDir) -> Bool {
        let url = dir.appendingPathComponent(Paths.slug(id) + ".ini")
        guard !id.isEmpty, !FileManager.default.fileExists(atPath: url.path) else { return false }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ini = text(id: id, width: main.monitorWidth, height: main.monitorHeight, active: active, profiles: main.profiles)
        return (try? ini.write(to: url, atomically: true, encoding: .utf8)) != nil
    }

    /// Cambia un identificador antiguo por el nuevo en zones.ini y en los archivos del monitor. Lo que ya exista con el
    /// identificador nuevo no se toca.
    public static func migrate(old: String, new: String, ini: URL = Paths.iniURL, in dir: URL = Paths.monitorsDir) {
        guard !old.isEmpty, !new.isEmpty, old != new else { return }
        let fm = FileManager.default
        for ext in ["ini", "json", "last"] {
            let from = dir.appendingPathComponent(Paths.slug(old) + "." + ext)
            let to = dir.appendingPathComponent(Paths.slug(new) + "." + ext)
            guard fm.fileExists(atPath: from.path), !fm.fileExists(atPath: to.path) else { continue }
            try? fm.moveItem(at: from, to: to)
            if ext == "ini" { setId(new, in: to) }
        }
        if let current = try? IniFile(contentsOf: ini), current.value("Monitor", "Id") == old { setId(new, in: ini) }
    }

    private static func setId(_ id: String, in url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        try? IniFile.setting(text, "Monitor", "Id", id).write(to: url, atomically: true, encoding: .utf8)
    }
}
