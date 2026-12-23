import AppKit
import ApplicationServices

/// Una ventana de otra aplicación, manejada con la API de Accesibilidad.
struct ForeignWindow {
    let element: AXUIElement
    let app: NSRunningApplication

    var processName: String { app.localizedName ?? app.bundleIdentifier ?? "?" }

    /// Posición y tamaño actuales (coordenadas de Accesibilidad: origen arriba a la izquierda de la pantalla principal).
    var frame: CGRect? {
        guard !Accessibility.isHung(app.processIdentifier) else { return nil }
        var pos: CFTypeRef?
        var size: CFTypeRef?
        guard Accessibility.ask(app.processIdentifier, { AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &pos) }) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let posValue = pos, let sizeValue = size else { return nil }
        var point = CGPoint.zero
        var dims = CGSize.zero
        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &dims) else { return nil }
        return CGRect(origin: point, size: dims)
    }

    /// ¿Ha desaparecido la ventana? No es lo mismo que no poder leerla ahora (la app puede estar colgada un momento).
    var isGone: Bool {
        if app.isTerminated { return true }
        guard !Accessibility.isHung(app.processIdentifier) else { return false }
        var pos: CFTypeRef?
        return Accessibility.ask(app.processIdentifier, { AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &pos) }) == .invalidUIElement
    }

    /// Coloca la ventana. Se hace en tres pasos (posición, tamaño, posición) porque algunas apps ajustan el tamaño al moverse.
    @discardableResult
    func setFrame(_ rect: CGRect) -> Bool {
        var origin = rect.origin
        var dims = rect.size
        guard let posValue = AXValueCreate(.cgPoint, &origin), let sizeValue = AXValueCreate(.cgSize, &dims) else { return false }
        let a = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, posValue)
        let b = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        let c = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, posValue)
        return a == .success && b == .success && c == .success
    }

    /// Un paso de animación: posición y tamaño sin la comprobación extra de `setFrame`.
    func setFrameStep(_ rect: CGRect) {
        var origin = rect.origin
        var dims = rect.size
        guard let posValue = AXValueCreate(.cgPoint, &origin), let sizeValue = AXValueCreate(.cgSize, &dims) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, posValue)
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
    }

    var isFullScreen: Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &value) == .success, let v = value else { return false }
        return (v as? Bool) ?? false
    }

    @discardableResult
    func setFullScreen(_ on: Bool) -> Bool {
        AXUIElementSetAttributeValue(element, "AXFullScreen" as CFString, (on ? kCFBooleanTrue : kCFBooleanFalse) as CFTypeRef) == .success
    }

    var isMinimized: Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXMinimizedAttribute as CFString, &value) == .success, let v = value else { return false }
        return (v as? Bool) ?? false
    }

    func sameWindow(as other: ForeignWindow) -> Bool {
        CFEqual(element, other.element)
    }
}

enum Accessibility {
    // Una app colgada no contesta, y el motor se quedaría esperándola (6 s por consulta de fábrica). Se espera poco y,
    // si no contesta, se la deja en paz unos segundos.
    private static var hungUntil: [pid_t: Date] = [:]

    /// Tiempo máximo de espera por consulta, para todas las apps. Se llama una vez al arrancar.
    static func limitWaiting() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    }

    static func isHung(_ pid: pid_t) -> Bool {
        guard let until = hungUntil[pid] else { return false }
        if Date() < until { return true }
        hungUntil[pid] = nil
        return false
    }

    /// Hace la consulta y anota la app si ha agotado la espera. Un fallo inmediato (una app que aún se está abriendo) no cuenta.
    static func ask(_ pid: pid_t, _ query: () -> AXError) -> AXError {
        let start = Date()
        let result = query()
        if result == .cannotComplete, Date().timeIntervalSince(start) >= 0.4 { hungUntil[pid] = Date().addingTimeInterval(5) }
        return result
    }

    /// ¿Tiene Zonely el permiso de Accesibilidad? Con `prompt` pide el permiso al sistema si falta.
    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    /// Abre el panel de Accesibilidad de Ajustes del Sistema.
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// La ventana que hay bajo un punto de la pantalla (coordenadas de Accesibilidad), si es de otra aplicación.
    static func window(at point: CGPoint) -> ForeignWindow? {
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &found) == .success,
              let element = found else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid != ProcessInfo.processInfo.processIdentifier,
              let app = NSRunningApplication(processIdentifier: pid) else { return nil }
        var windowValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &windowValue) == .success, let value = windowValue {
            return ForeignWindow(element: value as! AXUIElement, app: app)
        }
        var role: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
           (role as? String) == (kAXWindowRole as String) {
            return ForeignWindow(element: element, app: app)
        }
        return nil
    }

    /// La ventana en primer plano de la aplicación activa (nunca una ventana de Zonely).
    static func focusedWindow() -> ForeignWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier, !isHung(app.processIdentifier) else { return nil }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard ask(app.processIdentifier, { AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &value) }) == .success,
              let window = value else { return nil }
        return ForeignWindow(element: window as! AXUIElement, app: app)
    }
}
