; ============================================================
;  Banco de regresion de la DETECCION (sin navegador)
;
;  Pinta cada plantilla de images\ a escala 1:1 en una ventana sin
;  bordes y ejecuta contra ella el MISMO codigo de deteccion que usa
;  el bot. ImageSearch busca sobre la PANTALLA, asi que una captura
;  repintada es indistinguible del navegador para el detector.
;
;  Sirve para validar sin abrir Edge ni esperar a que salga un reto:
;    - que PrepararRecorte genera un recorte utilizable
;    - donde cae el pixel ancla y como de raro es
;    - que DetectarPlantilla encuentra la plantilla en la posicion
;      exacta en que se pinto
;
;  LOS MILISEGUNDOS QUE PUBLICA ESTE BANCO NO SON UNA MEDIDA. Dos motivos
;  independientes, los dos comprobados:
;    1. Se cronometra con A_TickCount, que en Windows avanza a saltos de
;       ~15,6 ms. Un "0 ms" en el log solo significa "menos de un tick".
;    2. La busqueda va acotada al tamano de la plantilla mas 20 px por
;       lado, no a la ventana entera como en el bot. El coste de
;       ImageSearch crece con el AREA de la region.
;  Para comparar anclas de verdad hay que buscar sobre el escritorio
;  completo y repetir varias veces (asi se obtuvieron las cifras que cita
;  la cabecera de PrimerPixelAncla en lib\gdi.ahk).
;
;  Uso:  ejecuta este script. Escribe el resultado en tools\banco.log
;        y lo muestra al terminar. ESC aborta.
;
;  DOS TRAMPAS DE AHK v1 QUE ESTE FICHERO EVITA (comprobadas):
;   1. 'Gui, Sim:Show, x0 y0 w% t.w% h% t.h%' NO carga: v1 no admite
;      expresiones EN MEDIO de un parametro. Hay que forzar la
;      expresion para el parametro ENTERO con '% '.
;   2. v1 escala las dimensiones de GUI por A_ScreenDPI/96. En una
;      pantalla al 150% un 'Gui, Show, w300 h120' produce una ventana
;      real de 450x180 y la plantilla repintada saldria un 50% mas
;      grande: 100% de fallos que pareceria una regresion del
;      detector. '-DPIScale' lo desactiva.
; ============================================================

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
SetWorkingDir, %A_ScriptDir%
SetBatchLines, -1
CoordMode, Pixel, Screen
CoordMode, Mouse, Screen

; --- Estado compartido que esperan las librerias (ver click_suiza.ahk) ---
global cfgFile, nivelLog, dryRun
global tolBoton, tolPenalti, tolPenaltiEscaneo, tolBandera, tolNombre
global vsX, vsY, vsW, vsH
global logFile, logBuffer, logHandle, logLineas, lastTick
global hLogWin, gdipToken, panelInvisibleParaCaptura

raiz := A_ScriptDir . "\.."

cfgFile   := raiz . "\config.ini"
nivelLog  := "debug"
dryRun    := true
tolBoton  := 50
tolPenalti := 60
tolPenaltiEscaneo := 60
tolBandera := 60
tolNombre  := 30
panelInvisibleParaCaptura := false

SysGet, vsX, 76
SysGet, vsY, 77
SysGet, vsW, 78
SysGet, vsH, 79

logFile   := A_ScriptDir . "\banco.log"
logBuffer := ""
logLineas := 0
lastTick  := 0
FileDelete, %logFile%
logHandle := FileOpen(logFile, "w", "UTF-8")

; Panel minimo: lib\log.ahk escribe en el control 'StatusText' de la GUI
; 'LogMsg'. Se coloca a la izquierda; la escena de prueba va a la derecha.
Gui, LogMsg:New, +HwndhLogWin +ToolWindow +AlwaysOnTop -Caption +E0x08000020
Gui, LogMsg:Color, FFFFE0
Gui, LogMsg:Font, s9, Consolas
Gui, LogMsg:Add, Edit, vStatusText ReadOnly Multi Left w540 h240, Banco de regresion...
Gui, LogMsg:Show, x10 y10 w560 h260 NoActivate

gdipToken := IniciarGdiPlus()
if (!gdipToken) {
    MsgBox, 4144, Banco, No pude iniciar GDI+. Aborto.
    ExitApp
}

; Donde se pinta la escena de prueba (a la derecha del panel, sin taparlo)
escenaX := 640
escenaY := 60

casos := []
casos.Push({nombre: "boton",   img: raiz . "\images\suiza_btn.png",      tol: tolBoton})
casos.Push({nombre: "penalti", img: raiz . "\images\penalti.png",        tol: tolPenaltiEscaneo})
casos.Push({nombre: "quiz",    img: raiz . "\images\prueba_bandera.png", tol: tolBandera})

pasa := 0
falla := 0
resumen := ""

Log("=== BANCO DE REGRESION DE LA DETECCION ===")
Log("Pantalla " . A_ScreenWidth . "x" . A_ScreenHeight . " | DPI " . A_ScreenDPI . " | escritorio virtual " . vsW . "x" . vsH)

For i, c in casos {
    if (!FileExist(c.img)) {
        Log("SALTADO [" . c.nombre . "]: no existe " . c.img)
        resumen .= "- " . c.nombre . ": SALTADO (falta la imagen)`n"
        continue
    }

    ref := PrepararRecorte(c.img)
    if (!IsObject(ref) || !ref.ok) {
        Log("FALLO [" . c.nombre . "]: PrepararRecorte no genero el recorte")
        resumen .= "- " . c.nombre . ": FALLO (no hay recorte)`n"
        falla++
        continue
    }

    ; De que color es el pixel ancla? Es el que ImageSearch compara primero
    ; para descartar candidatos, asi que su rareza influye en el coste. Pero
    ; NO es el unico factor ni el dominante: ver la tabla medida en la
    ; cabecera de PrimerPixelAncla (lib\gdi.ahk).
    anclaTxt := DescribirAncla(ref.det)

    ; --- pintar la plantilla a 1:1 ---
    Gui, Sim:New, -Caption +AlwaysOnTop +ToolWindow +E0x20 +HwndhSim
    Gui, Sim:-DPIScale                      ; v1 escalaria por A_ScreenDPI/96
    Gui, Sim:Margin, 0, 0
    Gui, Sim:Color, 202020
    rutaImg := c.img
    Gui, Sim:Add, Picture, % "x0 y0 w" ref.w " h" ref.h, %rutaImg%
    Gui, Sim:Show, % "x" escenaX " y" escenaY " w" ref.w " h" ref.h " NoActivate"
    Sleep, 300                              ; que el compositor la pinte

    ; comprobar que la ventana salio del tamano pedido (deteccion de la
    ; trampa del DPI: si sale 1,5x mas grande, el banco mentiria)
    WinGetPos, , , simW, simH, ahk_id %hSim%
    escalaOk := (Abs(simW - ref.w) <= 2 && Abs(simH - ref.h) <= 2)
    if (!escalaOk)
        Log("AVISO [" . c.nombre . "]: la ventana salio " . simW . "x" . simH . " y se pidio " . ref.w . "x" . ref.h)

    ; --- buscar la plantilla dentro de la escena ---
    rect := {x1: escenaX - 20, y1: escenaY - 20, x2: escenaX + ref.w + 20, y2: escenaY + ref.h + 20}
    t := A_TickCount
    r := DetectarPlantilla(ref, {}, {tol: c.tol, rect: rect, permitirEscaneo: true, margen: 40, ocultarPanel: false})
    ms := A_TickCount - t

    Gui, Sim:Destroy

    if (IsObject(r) && r.ok) {
        dx := r.x - escenaX
        dy := r.y - escenaY
        exacto := (Abs(dx) <= 2 && Abs(dy) <= 2)
        estado := exacto ? "OK" : "DESVIADO"
        Log(estado . " [" . c.nombre . "] encontrada en " . r.x . "," . r.y
          . " (esperado " . escenaX . "," . escenaY . ", desvio " . dx . "," . dy . ")"
          . " en " . ms . " ms via " . r.via . " | " . anclaTxt)
        resumen .= "- " . c.nombre . ": " . estado . "  " . ms . " ms  desvio " . dx . "," . dy . "`n    " . anclaTxt . "`n"
        if (exacto && escalaOk)
            pasa++
        else
            falla++
    } else {
        Log("FALLO [" . c.nombre . "]: no se encontro la plantilla repintada (" . ms . " ms) | " . anclaTxt)
        resumen .= "- " . c.nombre . ": FALLO (no encontrada, " . ms . " ms)`n    " . anclaTxt . "`n"
        falla++
    }
}

Log("=== RESULTADO: " . pasa . " ok, " . falla . " fallo(s) ===")
CerrarLog()
CerrarGdiPlus()

; Timeout de 20 s: asi el banco tambien se puede lanzar desatendido
; (desde un script, o encadenado) sin dejar un dialogo abierto.
MsgBox, % (falla = 0 ? 64 : 48), Banco de regresion, % "Resultado: " . pasa . " ok, " . falla . " fallo(s).`n`n" . resumen . "`nDetalle en tools\banco.log", 20
ExitApp

$Escape::
    Gui, Sim:Destroy
    CerrarLog()
    CerrarGdiPlus()
ExitApp

; ------------------------------------------------------------
; Describe el pixel (0,0) del recorte: es el que ImageSearch usa para
; descartar candidatos, asi que su "rareza" decide el coste de la
; busqueda. Saturacion = max(R,G,B) - min(R,G,B).
DescribirAncla(rutaDet) {
    p := AbrirBitmap(rutaDet)
    if (!p)
        return "ancla: no pude leer el recorte"
    col := 0
    DllCall("gdiplus\GdipBitmapGetPixel", "Ptr", p, "Int", 0, "Int", 0, "UIntP", col)
    CerrarBitmap(p)
    r := (col >> 16) & 0xFF
    g := (col >> 8) & 0xFF
    b := col & 0xFF
    mx := (r > g) ? r : g
    if (b > mx)
        mx := b
    mn := (r < g) ? r : g
    if (b < mn)
        mn := b
    sat := mx - mn
    ; El juicio es informativo, NO un veredicto de fallo. Un ancla poco
    ; saturada no es necesariamente mala: medido sobre el escritorio
    ; completo con el recorte de penalti.png (5 repeticiones), un ancla
    ; casi blanca RGB(244,246,248) tarda 200 ms y una saturada
    ; RGB(128,71,175) tarda 194 ms -- un 3%, no un factor de tres. Lo
    ; verdaderamente caro es un ancla OSCURA: RGB(15,60,35) tardo 15.259 ms,
    ; porque mucho.click es una pagina oscura y un pixel oscuro no descarta
    ; nada. La regla real es "raro en lo que haya en pantalla", no "saturado".
    ; Y cuando saturacion y ESTABILIDAD chocan gana la estabilidad: en
    ; penalti.png los unicos pixeles saturados estan en el guante, que es lo
    ; que se anima durante la prueba.
    if (sat > 70 && mx > 90)
        juicio := "saturado"
    else if (mx < 100)
        juicio := "OSCURO: revisa el coste, un ancla oscura puede ser lentisima"
    else
        juicio := "poco saturado (aceptable si es estable; ver README)"
    return "ancla RGB(" . r . "," . g . "," . b . ") saturacion " . sat . " -> " . juicio
}

#Include %A_ScriptDir%\..\lib\log.ahk
#Include %A_ScriptDir%\..\lib\gdi.ahk
#Include %A_ScriptDir%\..\lib\deteccion.ahk
