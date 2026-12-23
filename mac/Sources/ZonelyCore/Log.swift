import Foundation

/// Registro de actividad en `logs/gestor.log`, con el mismo formato que el motor de Windows:
/// `2026-10-24 12:00:00 [motor] INFO mensaje`.
public enum Log {
    private static let queue = DispatchQueue(label: "zonely.log")
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let maxSize: UInt64 = 1_048_576

    /// Al pasar de 1 MB, el registro pasa a `gestor.old.log` (como en Windows) y se empieza uno nuevo.
    private static func rotate() {
        let old = Paths.logDir.appendingPathComponent("gestor.old.log")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: Paths.logFile, to: old)
    }

    public static func write(_ message: String, level: String = "INFO", source: String = "motor") {
        let clean = message.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        queue.sync {
            let line = "\(formatter.string(from: Date())) [\(source)] \(level) \(clean)\n"
            Paths.ensureDirectories()
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: Paths.logFile) {
                let size = (try? handle.seekToEnd()) ?? 0
                try? handle.write(contentsOf: data)
                try? handle.close()
                if size > maxSize { rotate() }
            } else {
                try? data.write(to: Paths.logFile)
            }
        }
    }
}
