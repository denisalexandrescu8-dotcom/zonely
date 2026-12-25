import Foundation

/// Lector de `zones.ini`. Lo escribe sobre todo el panel; el motor solo cambia claves sueltas con `setting`.
/// Ignora líneas vacías y comentarios (`;` o `#` al principio) y los comentarios al final de un valor (` ;`).
public struct IniFile {
    public private(set) var sections: [String: [String: String]] = [:]
    public private(set) var sectionOrder: [String] = []

    public init(text: String) {
        var current: String?
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                let name = String(line.dropFirst().dropLast())
                current = name
                if sections[name] == nil {
                    sections[name] = [:]
                    sectionOrder.append(name)
                }
                continue
            }
            guard let section = current, let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = String(line[line.index(after: eq)...])
            if let comment = value.range(of: " ;") { value = String(value[..<comment.lowerBound]) }
            sections[section]?[key] = value.trimmingCharacters(in: .whitespaces)
        }
    }

    public init(contentsOf url: URL) throws {
        self.init(text: try String(contentsOf: url, encoding: .utf8))
    }

    /// El mismo texto con `key=value` en esa sección (la crea si falta). Conserva comentarios, orden y saltos de línea.
    /// La misma regla está en panel/ini.js (setIniValue).
    public static func setting(_ text: String, _ section: String, _ key: String, _ value: String) -> String {
        let eol = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var start: Int?
        var end = lines.count
        for (i, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                if start != nil { end = i; break }
                if line == "[\(section)]" { start = i }
                continue
            }
            guard start != nil, !line.hasPrefix(";"), let eq = line.firstIndex(of: "="),
                  line[..<eq].trimmingCharacters(in: .whitespaces) == key else { continue }
            lines[i] = "\(key)=\(value)"
            return lines.joined(separator: eol)
        }
        if let start = start {
            while end > start + 1, lines[end - 1].trimmingCharacters(in: .whitespaces).isEmpty { end -= 1 }
            lines.insert("\(key)=\(value)", at: end)
        } else {
            lines += ["", "[\(section)]", "\(key)=\(value)"]
        }
        return lines.joined(separator: eol)
    }

    public func value(_ section: String, _ key: String) -> String? {
        sections[section]?[key]
    }

    public func string(_ section: String, _ key: String, default fallback: String) -> String {
        let v = value(section, key) ?? ""
        return v.isEmpty ? fallback : v
    }

    public func int(_ section: String, _ key: String, default fallback: Int) -> Int {
        Int(value(section, key) ?? "") ?? fallback
    }

    public func bool(_ section: String, _ key: String, default fallback: Bool) -> Bool {
        guard let v = value(section, key), let n = Int(v) else { return fallback }
        return n == 1
    }

    /// Lista separada por comas (vacía si no hay nada).
    public func list(_ section: String, _ key: String) -> [String] {
        (value(section, key) ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
