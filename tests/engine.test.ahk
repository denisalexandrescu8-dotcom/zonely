#Requires AutoHotkey v2.0
#SingleInstance Off
#Warn All, StdOut
; Pruebas del motor de Windows: identificadores de monitor, escritura de zones.ini, cola de órdenes y barra de tareas.
; Uso:  AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\engine.test.ahk     (código de salida 0 = todo bien)
; Trabaja en una carpeta temporal: no toca la configuración de Zonely.
TestDir := A_Temp "\zonely-test-" A_TickCount
DirCreate(TestDir "\monitors")
DirCreate(TestDir "\ipc")
EnvSet("ZONELY_DATA", TestDir)
MonitorGet(MonitorGetPrimary(), &TestL, &TestT, &TestR, &TestB)
FileAppend("[General]`nProfile=dual`n[Monitor]`nWidth=1000`nHeight=500`n[Profile.dual]`nA=0,0,500,500`nB=500,0,500,500`n", TestDir "\zones.ini", "UTF-8-RAW")

#Include ..\lib\Log.ahk
#Include ..\lib\Strings.ahk
#Include ..\lib\Monitors.ahk
#Include ..\lib\Config.ahk
#Include ..\lib\Tray.ahk
#Include ..\lib\Zones.ahk
#Include ..\lib\Profiles.ahk
#Include ..\lib\GameMode.ahk
#Include ..\lib\Watcher.ahk
#Include ..\lib\Debug.ahk
#Include ..\lib\Dim.ahk
#Include ..\lib\CursorLock.ahk
#Include ..\lib\Snap.ahk
#Include ..\lib\Restore.ahk
#Include ..\lib\Hotkeys.ahk
#Include ..\lib\Ipc.ahk
#Include ..\lib\Updates.ahk

TestFails := 0
try {
    TestMonitorIds()
    TestIni()
    TestMigration()
    TestQueue()
    TestTaskbar()
    TestCursorLock()
} catch Error as e {
    TestFails++
    Say("ERROR: " e.Message " (" e.File ":" e.Line ")")
}
try DirDelete(TestDir, true)
Say(TestFails ? TestFails " pruebas han fallado" : "Todo bien")
ExitApp(TestFails ? 1 : 0)

Say(text) => FileAppend(text "`n", "*", "UTF-8-RAW")

Same(got, want, what) {
    global TestFails
    if got == want {
        Say("ok    " what)
        return
    }
    TestFails++
    Say("FALLO " what ": esperado «" want "», obtenido «" got "»")
}

TestMonitorIds() {
    Same(MonitorIdFromPath("\\?\DISPLAY#SAM7000#5&2a4f1c&0&UID4352#{e6f07b5f-ee97-4a90-b076-33f57bf4eaa7}"), "SAM7000-5_2a4f1c_0_UID4352", "identificador estable")
    Same(MonitorIdFromPath("\\.\DISPLAY1"), "", "sin identificador de dispositivo")
    Same(MonitorSlug("\\.\DISPLAY2"), "_DISPLAY2", "nombre de archivo como en el panel")
    Same(MonitorIdOf(MonitorGetPrimary()) != "", 1, "el monitor principal tiene identificador")
}

TestIni() {
    Same(IniSetText("; nota`r`n[Watcher]`r`nEnabled=1`r`n`r`n[Snap]`r`nKey=Alt`r`n", "Watcher", "Enabled", 0), "; nota`r`n[Watcher]`r`nEnabled=0`r`n`r`n[Snap]`r`nKey=Alt`r`n", "cambia una clave")
    Same(IniSetText("[A]`nx=1`n`n[B]`ny=2`n", "A", "z", 3), "[A]`nx=1`nz=3`n`n[B]`ny=2`n", "añade una clave")
    file := TestDir "\acentos.ini"
    FileAppend("; Mayús`n[Profile.Edición]`nA=1`n", file, "UTF-8-RAW")
    IniSet(file, "Snap", "Key", "Alt")
    Same(FileRead(file, "UTF-8"), "; Mayús`n[Profile.Edición]`nA=1`n`n`n[Snap]`nKey=Alt", "conserva los acentos")
}

TestMigration() {
    dir := TestDir "\migra"
    DirCreate(dir "\monitors")
    FileAppend("[Monitor]`nId=\\.\DISPLAY2`n", dir "\zones.ini", "UTF-8-RAW")
    FileAppend("[Monitor]`nId=\\.\DISPLAY2`n", dir "\monitors\_DISPLAY2.ini", "UTF-8-RAW")
    FileAppend("dual", dir "\monitors\_DISPLAY2.last", "UTF-8-RAW")
    MigrateMonitorId("\\.\DISPLAY2", "SAM7000-5_1", dir)
    Same(IniRead(dir "\zones.ini", "Monitor", "Id"), "SAM7000-5_1", "zones.ini pasa al identificador nuevo")
    Same(IniRead(dir "\monitors\SAM7000-5_1.ini", "Monitor", "Id"), "SAM7000-5_1", "los perfiles pasan al identificador nuevo")
    Same(FileRead(dir "\monitors\SAM7000-5_1.last"), "dual", "el último perfil se conserva")
    Same(FileExist(dir "\monitors\_DISPLAY2.ini"), "", "no queda el archivo antiguo")
}

TestQueue() {
    dir := TestDir "\ipc"
    for name in ["cmd-00000000000000002.txt", "cmd.txt", "cmd-00000000000000001.txt", "cmd-00000000000000003.tmp", "state.json"]
        FileAppend("watch`n", dir "\" name)
    names := ""
    for file in IpcPending(dir)
        names .= SubStr(file, StrLen(dir) + 2) " "
    Same(names, "cmd-00000000000000001.txt cmd-00000000000000002.txt cmd.txt ", "órdenes por orden de llegada")
}

; Ventana propia en la zona B: solo se calcula el rectángulo, no se mueve ni se encierra el ratón.
TestCursorLock() {
    Config.Load()
    Same(ListJoin(ListWithout(["a.exe", "B.exe"], "b.EXE")), "a.exe", "quita un programa de la lista")
    g := Gui("-Caption +ToolWindow")
    z := Config.Zones["B"].Whole
    g.Show("NA x" z.X " y" z.Y " w200 h200")
    WinMove(z.X, z.Y, z.W, z.H, g.Hwnd)
    exe := WinGetProcessName(g.Hwnd)
    Same(CursorLockRect(g.Hwnd), 0, "un programa cualquiera no bloquea el ratón")
    Config.GameProcesses := [exe]
    r := CursorLockRect(g.Hwnd)
    Same(r ? r[1] "," r[2] "," r[3] "," r[4] : "", z.X "," z.Y "," TestR "," (TestB - 2), "un juego encierra el ratón en su zona, sin el borde inferior")
    Config.CursorLockOff := [exe]
    Same(CursorLockRect(g.Hwnd), 0, "desactivado con el atajo")
    Config.CursorLockOff := [], Config.GameProcesses := [], Config.CursorLockOn := [exe]
    Same(CursorLockRect(g.Hwnd) != 0, 1, "activado con el atajo")
    g.Destroy()
    Config.Load()
}

TestTaskbar() {
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
    Config.Load()
    z := Config.Zones["B"]
    Same(z.Right "," z.Bottom, r "," b, "la zona termina donde empieza la barra de tareas")
    Same(z.Whole.Right "," z.Whole.Bottom, TestR "," TestB, "el modo juego usa la zona entera")
    IniSet(Config.IniPath, "General", "AvoidTaskbar", 0)
    Config.Load()
    Same(Config.Zones["B"].Bottom, TestB, "con el ajuste apagado, la zona ocupa el monitor entero")
}
