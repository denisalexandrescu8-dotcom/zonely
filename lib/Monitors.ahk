#Requires AutoHotkey v2.0
; ============================================================
;  Monitors.ahk - Identificador estable de cada monitor
;  Windows llama a los monitores \\.\DISPLAY1, \\.\DISPLAY2… y puede repartir esos nombres de otra forma al reconectar
;  pantallas. Para que cada monitor conserve sus perfiles se usa el identificador del propio dispositivo (modelo + conexión),
;  p. ej. SAM7000-5_2a4f1c_0_UID4352. MigrateMonitorIds() pasa al nuevo identificador lo guardado con el antiguo.
; ============================================================

MonitorIdCache := Map()        ; nombre de Windows -> identificador estable
MonitorIdCacheAt := 0
OnMessage(0x7E, (*) => MonitorIdsForget())                    ; WM_DISPLAYCHANGE: han cambiado las pantallas

MonitorIdsForget() {
    global MonitorIdCache := Map()
}

; Identificador estable del monitor número `index`. Si Windows no da el del dispositivo, su nombre de siempre.
MonitorIdOf(index) {
    global MonitorIdCache, MonitorIdCacheAt
    if A_TickCount - MonitorIdCacheAt > 2000 {                 ; se consulta en cada evento de ventana: se recuerda un momento
        MonitorIdCache := Map()
        MonitorIdCacheAt := A_TickCount
    }
    adapter := MonitorGetName(index)
    if !MonitorIdCache.Has(adapter)
        MonitorIdCache[adapter] := MonitorDeviceId(adapter)
    return MonitorIdCache[adapter]
}

MonitorDeviceId(adapter) {
    try {
        dd := Buffer(840, 0)                                   ; DISPLAY_DEVICE (ver MonitorModelName en Ipc.ahk)
        NumPut("UInt", 840, dd, 0)
        if DllCall("EnumDisplayDevicesW", "Str", adapter, "UInt", 0, "Ptr", dd, "UInt", 1) {      ; 1 = EDD_GET_DEVICE_INTERFACE_NAME
            id := MonitorIdFromPath(StrGet(dd.Ptr + 328, 128, "UTF-16"))
            if id != ""
                return id
        }
    }
    return adapter
}

; \\?\DISPLAY#SAM7000#5&2a4f1c&0&UID4352#{guid} -> SAM7000-5_2a4f1c_0_UID4352 ("" si no tiene esa forma).
MonitorIdFromPath(path) {
    parts := StrSplit(path, "#")
    if parts.Length < 3 || parts[2] = "" || parts[3] = ""
        return ""
    return RegExReplace(parts[2] "-" parts[3], "[^\w-]+", "_")
}

; Nombre de archivo de un monitor (como en el panel): \\.\DISPLAY2 -> _DISPLAY2.
MonitorSlug(id) => RegExReplace(id, "[^\w-]+", "_")

; Hasta la 0.62.1 se usaba \\.\DISPLAYn: se pasa a los identificadores estables. Hay que llamarla antes de Config.Load().
MigrateMonitorIds() {
    Loop MonitorGetCount()
        MigrateMonitorId(MonitorGetName(A_Index), MonitorIdOf(A_Index), DataDir)
}

; Lo que ya exista con el identificador nuevo no se toca.
MigrateMonitorId(old, new, dir) {
    if old = new || new = ""
        return
    for ext in ["ini", "json", "last"] {
        from := dir "\monitors\" MonitorSlug(old) "." ext, to := dir "\monitors\" MonitorSlug(new) "." ext
        if !FileExist(from) || FileExist(to)
            continue
        try {
            FileMove(from, to)
            if ext = "ini"
                IniSet(to, "Monitor", "Id", new)
        }
    }
    if IniRead(dir "\zones.ini", "Monitor", "Id", "") = old
        IniSet(dir "\zones.ini", "Monitor", "Id", new)
}

; IniRead lee como ANSI los .ini en UTF-8 sin BOM: «Edición» llega como «EdiciÃ³n». Devuelve el texto correcto
; (o el mismo, si no era UTF-8). Las secciones se siguen pidiendo a IniRead con el nombre sin convertir.
IniText(raw) {
    if !RegExMatch(raw, "[^\x00-\x7F]")
        return raw
    buf := Buffer(StrPut(raw, "CP0"))
    StrPut(raw, buf, "CP0")
    text := StrGet(buf, "UTF-8")
    return InStr(text, Chr(0xFFFD)) ? raw : text
}

; Cambia una clave de un .ini conservando lo demás tal cual (IniWrite no respeta los acentos de un archivo UTF-8 sin BOM).
; La misma regla está en panel/ini.js (setIniValue).
IniSet(path, section, key, value) {
    text := IniSetText(FileRead(path, "UTF-8"), section, key, value)
    tmp := path ".engine.tmp"
    f := FileOpen(tmp, "w", "UTF-8-RAW")
    f.Write(text)
    f.Close()
    Loop {                                             ; el panel puede tenerlo abierto justo ahora: se insiste hasta medio segundo
        try {
            FileMove(tmp, path, 1)
            return
        } catch Error as err {
            if A_Index >= 25
                throw err
        }
        Sleep(20)
    }
}

IniSetText(text, section, key, value) {
    eol := InStr(text, "`r`n") ? "`r`n" : "`n"
    lines := StrSplit(text, "`n", "`r")
    start := 0, last := 0, found := false
    for i, raw in lines {
        line := Trim(raw)
        if RegExMatch(line, "^\[(.+)\]$", &m) {
            if start
                break
            if m[1] = section
                start := i, last := i
            continue
        }
        if !start
            continue
        if line != ""
            last := i
        if SubStr(line, 1, 1) != ";" && InStr(line, "=") && Trim(SubStr(line, 1, InStr(line, "=") - 1)) = key {
            lines[i] := key "=" value
            found := true
            break
        }
    }
    if !found {
        if start
            lines.InsertAt(last + 1, key "=" value)
        else
            lines.Push("", "[" section "]", key "=" value)
    }
    out := ""
    for i, line in lines
        out .= (i = 1 ? "" : eol) line
    return out
}
