#Requires AutoHotkey v2.0
; ============================================================
;  CursorLock.ahk - El ratón no sale de la ventana del juego
;  Con un perfil con zonas y un juego en primer plano (modo juego, lista Games, detectado o activado con Win+Alt+L), encierra el
;  cursor en su ventana con ClipCursor. Al cambiar de ventana (Alt+Tab, tecla Windows...) se suelta.
;  Solo limita el cursor en Windows: no toca la ventana ni el proceso del juego.
;
;  zones.ini:  [CursorLock] Enabled=1    interruptor general (Ajustes del panel)
;                           Auto=1        detectar los juegos que no están en la lista
;                           On=a.exe     programas activados con el atajo
;                           Off=b.exe    juegos desactivados con el atajo
; ============================================================

CursorClip := 0            ; rectángulo [izq, arriba, der, abajo] que hemos puesto nosotros, o 0
CursorLockMs := 0          ; intervalo actual del temporizador

StartCursorLock() {
    CursorLockPace(250)
    OnExit((*) => CursorRelease())
}

; 50 ms mientras está bloqueado (Windows y algunos juegos deshacen el bloqueo); 250 ms en reposo.
CursorLockPace(ms) {
    global CursorLockMs
    if ms = CursorLockMs
        return
    CursorLockMs := ms
    SetTimer(CursorLockTick, ms)
}

CursorLockTick() {
    global CursorClip
    Critical "On"                                  ; nadie cambia de monitor (Config.UseAt) a medias
    rect := 0
    if Config.CursorLock && !A_IsSuspended
        try rect := CursorLockRect(WinExist("A"))  ; la ventana puede desaparecer entre medias
    if !rect {
        CursorRelease()
        CursorLockPace(250)
        return
    }
    now := CursorGetClip()
    ; Si el juego ya lo encierra en un hueco más pequeño, se respeta.
    if !(now[1] >= rect[1] && now[2] >= rect[2] && now[3] <= rect[3] && now[4] <= rect[4]) || (CursorClip && SameRect(now, CursorClip))
        if !SameRect(now, rect) {
            CursorSetClip(rect)
            CursorClip := rect
        }
    CursorLockPace(50)
}

; Rectángulo donde encerrar el ratón para esta ventana, o 0 si no toca.
CursorLockRect(hwnd) {
    if !hwnd || WinGetMinMax(hwnd) = -1 || HasValue(SystemClasses, WinGetClass(hwnd)) || !CursorLockWants(hwnd)
        return 0
    v := GetVisibleRect(hwnd)
    cx := (v["L"] + v["R"]) // 2, cy := (v["T"] + v["B"]) // 2
    Config.UseAt(cx, cy)
    zoned := Config.Zoned
    Config.UseMain()
    if !zoned
        return 0
    m := MonitorAreaAt(cx, cy)
    ; Los 2 px del borde inferior se dejan fuera: es donde la barra de tareas oculta detecta el ratón y aparece.
    rect := [Max(v["L"], m[1]), Max(v["T"], m[2]), Min(v["R"], m[3]), Min(v["B"], m[4] - 2)]
    return rect[3] > rect[1] && rect[4] > rect[2] ? rect : 0
}

; ¿Esta ventana es de las que bloquean el ratón? Lo elegido con el atajo gana sobre lo automático.
CursorLockWants(hwnd) {
    exe := WinGetProcessName(hwnd)
    if HasValue(Config.CursorLockOff, exe)
        return false
    return HasValue(Config.CursorLockOn, exe) || CursorLockIsGame(hwnd)
}

; ¿Es un juego? En modo juego, de la lista Games o detectado (si la detección está encendida).
CursorLockIsGame(hwnd) => GameSaved.Has(hwnd) || IsGameWindow(hwnd) || (Config.CursorLockAuto && DetectedGame(hwnd))

; Detección: la lista de juegos que lleva el propio Windows (la de la Game Bar) o, si aún no está en ella, una ventana sin
; barra de título de un programa instalado en la carpeta de juegos de una tienda. Solo se mira dónde está el programa.
DetectedGame(hwnd) {
    static last := { hwnd: 0, pid: 0, kind: "", at: 0 }
    pid := WinGetPID(hwnd)
    if hwnd != last.hwnd || pid != last.pid || (last.kind != "windows" && A_TickCount - last.at > 15000) {
        same := hwnd = last.hwnd && pid = last.pid, before := last.kind         ; Windows puede apuntarlo con el juego ya abierto
        last := { hwnd: hwnd, pid: pid, kind: GameKind(hwnd), at: A_TickCount }
        if last.kind = "windows" && !(same && before = last.kind)
            Log("Juego detectado: " WinGetProcessName(hwnd))
    }
    if last.kind = "windows"
        return true
    if last.kind != "tienda" || (WinGetStyle(hwnd) & 0xC00000) = 0xC00000
        return false
    WinGetPos(, , &w, &h, hwnd)
    return w >= 800 && h >= 600                    ; no las ventanitas de carga
}

; "windows" (está en su lista de juegos), "tienda" (carpeta de juegos de una tienda) o "".
GameKind(hwnd) {
    path := ""
    try path := WinGetProcessPath(hwnd)
    name := path = "" ? WinGetProcessName(hwnd) : ""   ; algunos anti-cheat no dejan ver la ruta: basta el nombre
    try Loop Reg, "HKCU\System\GameConfigStore\Children", "K" {
        known := RegRead(A_LoopRegKey "\" A_LoopRegName, "MatchedExeFullPath", "")
        if known = ""
            continue
        if path != "" ? known = path : SubStr(known, InStr(known, "\", , -1) + 1) = name
            return "windows"
    }
    return IsStoreGamePath(path) ? "tienda" : ""
}

IsStoreGamePath(path) {
    if path ~= "i)\\(wallpaper_engine|Launcher|Riot Client|DirectXRedist|_CommonRedist)\\"
        return false
    return path ~= "i)\\(steamapps\\common|Epic Games|Riot Games|XboxGames|GOG Games|GOG Galaxy\\Games|Ubisoft Game Launcher\\games|EA Games|Origin Games)\\" ? true : false
}

; Win+Alt+L: activa o desactiva el bloqueo en el programa de la ventana activa, y lo recuerda.
ToggleCursorLock() {
    if !(hwnd := ActiveManageable())
        return
    exe := WinGetProcessName(hwnd)
    turnOn := !(Config.CursorLock && CursorLockWants(hwnd))
    Config.CursorLockOn := ListWithout(Config.CursorLockOn, exe)
    Config.CursorLockOff := ListWithout(Config.CursorLockOff, exe)
    if turnOn {
        if !Config.CursorLock {
            Config.CursorLock := true
            SaveOption("CursorLock", "Enabled", 1)
        }
        if !CursorLockIsGame(hwnd) || GameSaved.Has(hwnd)          ; el modo juego se acaba; la elección se recuerda
            Config.CursorLockOn.Push(exe)
    } else if CursorLockIsGame(hwnd)
        Config.CursorLockOff.Push(exe)
    SaveOption("CursorLock", "On", ListJoin(Config.CursorLockOn))
    SaveOption("CursorLock", "Off", ListJoin(Config.CursorLockOff))
    CursorLockTick()
    Notify(turnOn ? T("Ratón bloqueado en esta ventana") : T("Ratón libre"))
    Log("Bloqueo del ratón " (turnOn ? "ON" : "OFF") ": " exe)
}

ListWithout(list, value) {
    out := []
    for item in list
        if item != value                           ; sin distinguir mayúsculas
            out.Push(item)
    return out
}

ListJoin(list) {
    out := ""
    for item in list
        out .= (out = "" ? "" : ",") item
    return out
}

SameRect(a, b) => a[1] = b[1] && a[2] = b[2] && a[3] = b[3] && a[4] = b[4]

CursorGetClip() {
    rc := Buffer(16, 0)
    DllCall("GetClipCursor", "ptr", rc)
    return [NumGet(rc, 0, "int"), NumGet(rc, 4, "int"), NumGet(rc, 8, "int"), NumGet(rc, 12, "int")]
}

CursorSetClip(r) {
    rc := Buffer(16)
    NumPut("int", r[1], "int", r[2], "int", r[3], "int", r[4], rc)
    DllCall("ClipCursor", "ptr", rc)
}

; Suelta el ratón solo si el bloqueo que hay es el nuestro (otro programa puede haber puesto el suyo).
CursorRelease() {
    global CursorClip
    if CursorClip && SameRect(CursorGetClip(), CursorClip)
        DllCall("ClipCursor", "ptr", 0)
    CursorClip := 0
}
