; ============================================================
;  Mundial de Clicks - Auto Clicker (vota por Suiza)
;  AutoHotkey v1.1 | https://mucho.click | navegador: Microsoft Edge
;
;  Imagenes de referencia (capturar con capturar_suiza.ahk, con la
;  ventana MAXIMIZADA):
;    images\suiza_btn.png       -> celda/boton del pais a votar
;    images\penalti.png         -> porteria de la prueba de penalti
;    images\prueba_bandera.png  -> CARD COMPLETO del reto de banderas
;                                  (encabezado + fila de las 3 banderas)
;    images\bloqueo.png         -> pantalla de bloqueo (opcional)
;
;  Funcionalidad:
;  - Arranca sin confirmacion y recuerda la ultima posicion del boton
;  - Clicks humanizados (posicion e intervalo aleatorios)
;  - Auto-ajuste: prueba rafagas corta/media/larga (1-4 / 20-30 / 50-70)
;    y, midiendo la actividad del contador "+1 xN", explota la mas
;    efectiva (bandit epsilon-greedy cada 'ventanaEval' clicks)
;  - Resuelve el PENALTI (tiro entre 3 areas)
;  - Reto de banderas: reconoce el pais pedido y clickea su bandera; si no
;    lo conoce lo resuelve por recorrido y APRENDE el par para la proxima
;  - Sesion InPrivate: abre una si no hay y la renueva al bloquearse
;  - Si el bloqueo persiste tras renovar la sesion (bloqueo por IP), avisa
;    y se detiene (esta version de demo no cambia la IP)
;  - Ante la verificacion de Cloudflare se pausa y avisa (no la resuelve)
;  - Deteccion por recorte anclado en pixel distintivo (*_det.png):
;    ImageSearch en milisegundos
;  - Log con tiempos en click_suiza.log y en pantalla
;  - ESC detiene y cierra; F9 pausa / reanuda
; ============================================================

#Requires AutoHotkey v1.1.33+
#Persistent
#NoEnv
#SingleInstance Force
SetWorkingDir, %A_ScriptDir%
SetBatchLines, -1
SetWinDelay, 20
SendMode, Input
CoordMode, Pixel, Screen
CoordMode, Mouse, Screen
CoordMode, ToolTip, Screen

; ============================================================
;  CONFIGURACION
; ============================================================
jitterPct       := 35       ; variacion aleatoria de los delays en %
tolerance       := 50       ; tolerancia unica de ImageSearch (0-255)

; --- Auto-ajuste adaptativo (bandit) de la estrategia de clicks ---
; Cada 'ventanaEval' clicks se mide la actividad del contador "+1 xN"
; (animacion detectada por checksum GDI): mas actividad = mas clicks
; contabilizados. Se compara la actividad de cada RAFAGA (corta 1-4 /
; media 20-30 / larga 50-70) y se explota la mejor. (La deteccion de
; bloqueo NO va aqui, sino por congelamiento del recorte, mas abajo.)
autoAjuste      := true
ventanaEval     := 300       ; clicks por ventana de evaluacion (solo auto-ajuste)
paisObjetivo    := "Suiza"   ; pais que se vota (solo para mostrar en pantalla)
epsilonExplor   := 0.25      ; probabilidad de explorar otra estrategia
intraClick      := 35        ; ms entre clicks dentro de una rafaga
maxClicksTotal  := 0         ; tope total de clicks (0 = infinito; ESC detiene)

; --- Deteccion de bloqueo por CONGELAMIENTO de la etiqueta (rapida) ---
; Cada 'clicksPorCheck' clicks se compara (ImageSearch) un recorte de la zona
; de la etiqueta "+1 xN" contra el del periodo anterior. Si es IGUAL, la
; etiqueta no cambio = contador congelado = bloqueo.
clicksPorCheck  := 100       ; clicks entre cada comparacion del recorte
tolCrop         := 15        ; tolerancia ImageSearch del recorte (0 = identico)

; --- Prueba del penalti ---
tolPenalti          := 60   ; tolerancia para detectar la porteria
esperaPenalti       := 1500 ; ms entre pateos (animacion)
maxIntentosPenalti  := 40   ; tope de pateos por prueba

; --- Prueba "QUE SELECCION ES" (elegir bandera) ---
tolBandera          := 60   ; tolerancia ImageSearch de la bandera entre los slots
tolNombre           := 30   ; tolerancia ImageSearch de la linea "Toca la bandera de X"
esperaBandera       := 1200 ; ms tras clickear una bandera
maxIntentosBandera  := 30   ; tope de intentos por prueba
; La posicion de las 3 banderas se mide sola desde la captura del card con
; medir_slots.ps1 -> prueba_bandera_geo.ini.
; APRENDIZAJE: la primera vez que sale un pais, se resuelve por recorrido
; secuencial; al acertar, se guarda el par (imagen de la linea del reto <->
; imagen de la bandera correcta) en images\aprendidas. En los siguientes
; retos ese pais se reconoce por ImageSearch y se clickea su bandera directo.

; --- Reinicio de sesion para limpiar el bloqueo del sitio ---
; Metodo: ventana InPrivate nueva (sin cookies). Edge mantiene su base
; de cookies bloqueada mientras corre, asi que en vez de borrar del
; disco se abre una sesion privada limpia.
resetActivo       := true   ; false = desactiva todo el manejo de sesion
urlJuego          := "https://mucho.click/"  ; URL del reto (fuente de verdad)
tolBloqueo        := 55     ; tolerancia para detectar images\bloqueo.png (opcional)
esperaCargaReset  := 3500   ; ms de espera a que cargue la pagina tras reabrir
maxResetsBloqueo  := 1      ; reinicios de sesion a intentar antes de concluir bloqueo por IP
; Al detectar congelamiento (ver arriba) se reinicia la sesion InPrivate. Si
; tras 'maxResetsBloqueo' reinicio(s) la etiqueta SIGUE congelada = BLOQUEO POR
; IP (reabrir tabs no ayuda): se avisa y se detiene (esta version no cambia la
; IP). Una recuperacion SOSTENIDA (2 chequeos con cambio seguidos) limpia el
; contador, por si fue un bloqueo por cookies que el reinicio si resolvio.
; ============================================================

pausado := false          ; F9 alterna pausa/continuar (ver hotkey abajo)

posFile          := A_ScriptDir . "\ultima_pos.ini"
penaltiImg       := A_ScriptDir . "\images\penalti.png"
pruebaBanderaImg := A_ScriptDir . "\images\prueba_bandera.png"
bloqueoImg       := A_ScriptDir . "\images\bloqueo.png"
logFile    := A_ScriptDir . "\click_suiza.log"
logBuffer  := ""
lastTick   := 0
tInicio    := A_TickCount

FileDelete, %logFile%

; Cache de la posicion de la prueba de penal (chequeos instantaneos)
IniRead, penX, %posFile%, penalti, x
IniRead, penY, %posFile%, penalti, y
if (penX = "ERROR") {
    penX := ""
    penY := ""
}

; Cache de la posicion de la prueba de banderas
IniRead, quizX, %posFile%, quiz, x
IniRead, quizY, %posFile%, quiz, y
if (quizX = "ERROR") {
    quizX := ""
    quizY := ""
}

; --- Imagen del boton de referencia ---
imgBoton := ""
if FileExist(A_ScriptDir . "\images\suiza_btn.png")
    imgBoton := A_ScriptDir . "\images\suiza_btn.png"

if (imgBoton = "") {
    MsgBox, 4144, Error - Imagen no encontrada, No se encontro la imagen del boton en:`n%A_ScriptDir%\images\`n`nEjecuta capturar_suiza.ahk primero.
    ExitApp
}

; --- Ventana de log: esquina inferior-izquierda, sin robar foco
;     y transparente a los clicks ---
logW := 560
logH := 220
logX := 10
logY := A_ScreenHeight - logH - 130   ; sobre la barra de tareas, con margen (para el video demo)
Gui, LogMsg:New, +HwndhLogWin +ToolWindow +AlwaysOnTop -Caption +E0x08000020
Gui, LogMsg:Color, FFFFE0
Gui, LogMsg:Font, s9, Consolas
Gui, LogMsg:Add, Edit, vStatusText ReadOnly Multi Left w540 h200, Iniciando...
WinSet, Transparent, 235, ahk_id %hLogWin%
Gui, LogMsg:Show, x%logX% y%logY% w%logW% h%logH% NoActivate

Log("=== click_suiza iniciado | pantalla " . A_ScreenWidth . "x" . A_ScreenHeight . " ===")
Log("Config: auto-ajuste " . (autoAjuste ? "ON" : "OFF") . ", ventana " . ventanaEval . " clicks, objetivo " . paisObjetivo . ", jitter +/-" . jitterPct . "%")

; --- GDI+ para capturar zonas de pantalla a PNG (aprendizaje de banderas) ---
DllCall("LoadLibrary", "Str", "gdiplus")
VarSetCapacity(gdipSI, 16, 0)
NumPut(1, gdipSI, 0, "UInt")   ; GdiplusVersion = 1
gdipToken := 0
DllCall("gdiplus\GdiplusStartup", "PtrP", gdipToken, "Ptr", &gdipSI, "Ptr", 0)

Fase("Iniciando...")   ; rotulo de fase para el video (ver tools\grabar_demo.ahk)

; --- Preparar recortes de deteccion ---
refBtn := PrepararDet(imgBoton)
if (!refBtn.ok) {
    Log("ERROR: no pude preparar el recorte de deteccion del boton")
    MsgBox, 4144, Error, No se pudo generar el recorte de deteccion del boton.`nRevisa images\suiza_btn.png
    ExitApp
}

penaltiRef := ""
if (FileExist(penaltiImg)) {
    pr := PrepararDet(penaltiImg)
    if (pr.ok)
        penaltiRef := pr
    else
        Log("AVISO: fallo el recorte del penalti - no detectare la prueba")
} else {
    Log("AVISO: falta images\penalti.png - no podre detectar la prueba del penalti")
}

; --- Prueba de banderas: recorte de deteccion del card completo ---
quizRef := ""
if (FileExist(pruebaBanderaImg)) {
    qr := PrepararDet(pruebaBanderaImg)
    if (qr.ok)
        quizRef := qr
    else
        Log("AVISO: fallo el recorte de la prueba de banderas")
} else {
    Log("AVISO: falta images\prueba_bandera.png - no detectare la prueba de banderas")
}

; Geometria del quiz: mide la fila de banderas dentro de la captura
; del panel para saber exactamente donde clickear (auto-calibrado)
quizGeo := ""
if (IsObject(quizRef)) {
    qg := PrepararGeoQuiz(pruebaBanderaImg)
    if (qg.ok) {
        quizGeo := qg
        Log("Geometria quiz: fila y=" . qg.fy . " banderas x=" . qg.xs[1] . "," . qg.xs[2] . "," . qg.xs[3])
    } else {
        Log("AVISO: no medi las banderas; usare proporciones por defecto")
    }
}

; --- Banderas aprendidas: pares (linea del reto <-> bandera correcta) ---
dirApre := A_ScriptDir . "\images\aprendidas"
if (!FileExist(dirApre))
    FileCreateDir, %dirApre%
aprendidas := []
Loop {
    nf := dirApre . "\nombre_" . A_Index . ".png"
    ff := dirApre . "\bandera_" . A_Index . ".png"
    if (!FileExist(nf) || !FileExist(ff))
        break
    fw := 0
    fh := 0
    TamanoImagen(ff, fw, fh)
    aprendidas.Push({nom: nf, flag: ff, fw: fw, fh: fh})
}
Log("Banderas aprendidas: " . aprendidas.Length() . "/16")

; --- Buscar ventana de Edge ---
t := A_TickCount
edgeHwnd := EncontrarEdge()
if (edgeHwnd = 0) {
    Log("ERROR: no hay ventana de Edge")
    MsgBox, 4144, Error, No se encontro MS Edge abierto.`nAbre mucho.click en Edge y vuelve a ejecutar este script.
    ExitApp
}
WinGetTitle, tituloEncontrado, ahk_id %edgeHwnd%
Log("Edge encontrado: '" . SubStr(tituloEncontrado, 1, 50) . "' (" . (A_TickCount - t) . " ms)")
ventanaOriginal := edgeHwnd   ; ventana normal del usuario; se excluye en los reinicios

ActivarEdge(edgeHwnd)

; --- Manejo de sesion: URL del juego ---
gameURL := ""
esInPrivate := false
bloqueoRef := ""
if (resetActivo) {
    ; Leer la URL del tab actual; usarla SOLO si es de mucho.click.
    ; Si no (p.ej. la ventana encontrada era LinkedIn u otra), usar la
    ; URL por defecto del reto para no abrir InPrivate en el sitio erroneo.
    urlLeida := CapturarURL(edgeHwnd)
    if (InStr(urlLeida, "mucho.click")) {
        gameURL := urlLeida
    } else {
        gameURL := urlJuego
        Log("URL leida no es mucho.click ('" . SubStr(urlLeida, 1, 40) . "'); uso por defecto")
    }
    Log("URL del juego: " . gameURL)
    ; deteccion secundaria opcional: imagen de bloqueo
    if (FileExist(bloqueoImg)) {
        br := PrepararDet(bloqueoImg)
        if (br.ok)
            bloqueoRef := br
    }
}

; --- Asegurar que trabajamos en una ventana InPrivate ---
; La ventana encontrada puede ser un tab NORMAL del usuario. Detectamos
; por el titulo ("[InPrivate]" / "InPrivado"). Si NO es InPrivate, abrimos
; una sesion InPrivate limpia y pasamos a trabajar sobre ella. La ventana
; normal original se mantiene intacta (ResetSesion no la cierra).
if (resetActivo) {
    esInPrivate := (InStr(tituloEncontrado, "InPrivate") || InStr(tituloEncontrado, "InPrivad"))
    esJuego     := (InStr(tituloEncontrado, "Mundial") || InStr(tituloEncontrado, "mucho") || InStr(tituloEncontrado, "Clicks"))
    if (!esInPrivate || !esJuego) {
        Log("La ventana actual no es una InPrivate de mucho.click; abro una nueva")
        tmpPriv := false   ; al arrancar NO cerrar la ventana encontrada
        if (ResetSesion(edgeHwnd, tmpPriv, gameURL)) {
            esInPrivate := tmpPriv
            WinGetTitle, tituloEncontrado, ahk_id %edgeHwnd%
            Log("Ahora en InPrivate: '" . SubStr(tituloEncontrado, 1, 50) . "'")
        } else {
            Log("AVISO: no pude abrir InPrivate; sigo en la ventana actual")
        }
    } else {
        Log("Ventana InPrivate de mucho.click detectada; la reutilizo")
    }
}

; ============================================================
;  LOCALIZAR EL BOTON (cache -> escaneo -> ¿penalti? -> reintento)
; ============================================================
IniRead, uX, %posFile%, boton, x
IniRead, uY, %posFile%, boton, y
IniRead, uRuta, %posFile%, boton, ruta
cacheValida := (uX != "ERROR" && uRuta = imgBoton)
Log("Cache ultima_pos.ini: " . (cacheValida ? "x=" . uX . " y=" . uY : "no valida"))

res := {ok: false}
Loop, 3 {
    if (cacheValida)
        res := BuscarRapido(refBtn, tolerance, uX, uY)
    if (!res.ok)
        res := BuscarBoton(refBtn, tolerance, edgeHwnd)
    if (res.ok)
        break
    ; el boton no aparece: ¿habra alguna prueba en pantalla?
    if (!ManejarPenalti(edgeHwnd) && !ManejarPruebaBandera(edgeHwnd))
        break
}

usaImagen := false
if (res.ok) {
    usaImagen := true
    foundX := res.x
    foundY := res.y
    btnW := refBtn.w
    btnH := refBtn.h
    GuardarPos(posFile, foundX, foundY, imgBoton)
    Log("Boton Suiza en " . foundX . "," . foundY)
} else {
    Log("Boton no encontrado - MODO MANUAL (mira el cuadro de dialogo)")
    MsgBox, 4160, Imagen no encontrada,
        (LTrim
        No se encontro el boton Suiza en pantalla.

        MODO MANUAL:
        1. Haz clic en OK
        2. Coloca el puntero del mouse ENCIMA del boton Suiza
        3. Presiona F8 y empieza de inmediato

        (Para el modo automatico, recaptura la imagen
        con capturar_suiza.ahk y vuelve a intentar)
        )
    Log("Esperando F8...")
    KeyWait, F8, D
    MouseGetPos, mx, my
    foundX := mx
    foundY := my
    btnW := 0
    btnH := 0
    Log("Posicion manual: " . mx . "," . my)
}

; --- Zona de click aleatoria (humanizado) ---
zx1 := 0
zy1 := 0
zx2 := 0
zy2 := 0
CalcularZona(foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2)

; ============================================================
;  LOOP PRINCIPAL (rafagas + auto-ajuste por ACTIVIDAD del contador)
; ============================================================
Log("CLICKEANDO (listo en " . (A_TickCount - tInicio) . " ms) - ESC detiene, F9 pausa")

totalClicksOK := 0
tipX := logX
tipY := logY - 60
botonUbicado  := true

; --- Estrategias de RAFAGA y estado del bandit epsilon-greedy ---
estrategias := []
estrategias.Push({nombre: "corta 1-4",   bMin: 1,  bMax: 4,  pausa: 130})
estrategias.Push({nombre: "media 20-30", bMin: 20, bMax: 30, pausa: 230})
estrategias.Push({nombre: "larga 50-70", bMin: 50, bMax: 70, pausa: 380})
estN := estrategias.Length()
estScore := []   ; media movil de actividad/seg lograda por cada estrategia
estVeces := []   ; ventanas evaluadas con cada estrategia
Loop, %estN% {
    estScore.Push(0.0)
    estVeces.Push(0)
}
estActual := 1   ; se empieza por la mas corta
if (!autoAjuste)
    estActual := 2   ; sin auto-ajuste: estrategia media fija

; --- Estado de la ventana de evaluacion (medicion local) ---
clicksVentana := 0
tVentana  := A_TickCount
cambios   := 0     ; nº de veces que la zona del contador cambio (animo)
muestras  := 0     ; nº de muestras tomadas de esa zona
hashPrev  := -1
primeraIter := true
avisoReto := false   ; para no repetir el aviso del reto de Cloudflare
resetsBloqueo := 0   ; reinicios por bloqueo acumulados (deteccion de bloqueo por IP)
ventanasBuenas := 0  ; chequeos con CAMBIO seguidos (para limpiar resetsBloqueo)
clicksCheck := 0     ; clicks acumulados para el chequeo de congelamiento
cropPrevFile := A_Temp . "\click_suiza_bloqueo.png"  ; recorte del periodo anterior
cropPrevListo := false

While (maxClicksTotal = 0 || totalClicksOK < maxClicksTotal) {
    EsperarSiPausado()
    ActivarEdge(edgeHwnd)

    ; --- 1) PRUEBAS primero (penal / bandera): tambien congelan el conteo ---
    huboPrueba := false
    if (!primeraIter) {
        huboPrueba := ManejarPenalti(edgeHwnd)
        if (ManejarPruebaBandera(edgeHwnd))
            huboPrueba := true
        if (huboPrueba && usaImagen) {
            r2 := BuscarRapido(refBtn, tolerance, foundX, foundY)
            if (!r2.ok)
                r2 := BuscarBoton(refBtn, tolerance, edgeHwnd)
            if (r2.ok) {
                foundX := r2.x
                foundY := r2.y
                CalcularZona(foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2)
                GuardarPos(posFile, foundX, foundY, imgBoton)
                Log("Boton reubicado en " . foundX . "," . foundY)
            }
        }
    }
    primeraIter := false

    ; --- 2) Si el boton no esta ubicado (reinicio previo fallido), ubicarlo
    ;        ahora; nunca clickear a ciegas ---
    if (resetActivo && !botonUbicado) {
        rb := BuscarBoton(refBtn, tolerance, edgeHwnd)
        if (!rb.ok && (ManejarPenalti(edgeHwnd) || ManejarPruebaBandera(edgeHwnd)))
            rb := BuscarBoton(refBtn, tolerance, edgeHwnd)
        if (rb.ok) {
            foundX := rb.x
            foundY := rb.y
            CalcularZona(foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2)
            GuardarPos(posFile, foundX, foundY, imgBoton)
            botonUbicado := true
            avisoReto := false
            ToolTip
            Log("Boton reubicado en " . foundX . "," . foundY)
        } else if (RetoHumano(edgeHwnd)) {
            ; Verificacion de Cloudflare ("No soy un robot"): NO la resuelve
            ; el bot; se pausa y le pide al usuario que de ese unico clic.
            ; Continua solo en cuanto vuelve a detectar el boton.
            Fase("Verificacion de Cloudflare (hazla tu)")
            ToolTip, % "*** VERIFICACION DE CLOUDFLARE ***`nCompleta el checkbox 'No soy un robot' en el navegador.`nEl bot continua solo al detectar el boton de Suiza.", %tipX%, %tipY%
            if (!avisoReto) {
                Log("Reto de Cloudflare detectado: completa la verificacion manualmente (el bot sigue solo)")
                avisoReto := true
            }
            Sleep, 1500
            continue
        } else {
            Log("Boton aun no ubicado; espero sin clickear")
            Sleep, 1500
            continue
        }
    }

    ; --- zona del contador "+1 xN" (se recalcula por si el boton se reubico) ---
    zcW := (btnW < 10) ? 200 : btnW
    zcH := (btnH < 10) ? 60 : btnH
    CalcularZonaContador(foundX, foundY, zcW, zcH, lblX1, lblY1, lblX2, lblY2)
    lblW := lblX2 - lblX1
    lblH := lblY2 - lblY1

    ; --- 3) Una RAFAGA segun la estrategia actual (posicion e intervalo aleatorios) ---
    Fase("Votando por " . paisObjetivo)
    est := estrategias[estActual]
    Random, burst, % est.bMin, % est.bMax
    intraMin := Round(intraClick * (100 - jitterPct) / 100)
    intraMax := Round(intraClick * (100 + jitterPct) / 100)
    Loop, %burst% {
        EsperarSiPausado()
        Random, rx, %zx1%, %zx2%
        Random, ry, %zy1%, %zy2%
        Click, %rx%, %ry%
        totalClicksOK++
        clicksVentana++
        ToolTip, % paisObjetivo . " | " . est.nombre . " | ventana " . clicksVentana . "/" . ventanaEval . "`nTotal: " . totalClicksOK . " clicks - ESC detiene / F9 pausa", %tipX%, %tipY%
        Random, dRnd, %intraMin%, %intraMax%
        Sleep, %dRnd%
        ; muestra de actividad del contador (una por click)
        if (autoAjuste) {
            h := HashZona(lblX1, lblY1, lblW, lblH)
            muestras++
            if (hashPrev != -1 && h != hashPrev)
                cambios++
            hashPrev := h
        }
    }

    ; --- Chequeo de bloqueo por CONGELAMIENTO cada 'clicksPorCheck' clicks ---
    ;     Justo tras la rafaga (etiqueta recien dibujada) compara un recorte de
    ;     la zona de la etiqueta contra el del periodo anterior; si es IGUAL, el
    ;     contador no cambio = congelado = bloqueo.
    clicksCheck += burst
    if (resetActivo && clicksCheck >= clicksPorCheck) {
        clicksCheck := 0
        congelado := false
        if (cropPrevListo) {
            sbx1 := (lblX1 - 4 > 0) ? lblX1 - 4 : 0
            sby1 := (lblY1 - 4 > 0) ? lblY1 - 4 : 0
            sbx2 := lblX2 + 4
            sby2 := lblY2 + 4
            ImageSearch, cbx, cby, %sbx1%, %sby1%, %sbx2%, %sby2%, *%tolCrop% %cropPrevFile%
            congelado := (ErrorLevel = 0)
            Log("Check congelamiento: " . (congelado ? "IGUAL (posible bloqueo)" : "cambio (activo)"))
        }
        if (congelado && (ManejarPenalti(edgeHwnd) || ManejarPruebaBandera(edgeHwnd))) {
            ; el congelamiento era por una PRUEBA en pantalla, no un bloqueo
            Log("Congelado por una PRUEBA; resuelta")
            ventanasBuenas := 0
            if (usaImagen) {
                r3 := BuscarBoton(refBtn, tolerance, edgeHwnd)
                if (r3.ok) {
                    foundX := r3.x
                    foundY := r3.y
                    CalcularZona(foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2)
                }
            }
            cropPrevListo := false
        } else if (congelado) {
            ; bloqueo real. Si ya se reinicio 'maxResetsBloqueo' veces y la
            ; etiqueta SIGUE congelada, es bloqueo por IP (reabrir no ayuda)
            ; -> avisar y salir. Si no, reiniciar la sesion una vez mas.
            ventanasBuenas := 0
            if (resetsBloqueo >= maxResetsBloqueo) {
                Log("BLOQUEO POR IP: reinicie " . resetsBloqueo . " vez(ces) y la etiqueta sigue congelada. Deteniendo.")
                Fase("BLOQUEO POR IP - deteniendo")
                ToolTip
                MsgBox, 4144, Bloqueo por IP detectado,
                    (LTrim
                    El sitio dejo de contabilizar los clicks y abrir una
                    sesion InPrivate nueva NO lo resolvio: es un bloqueo
                    por IP temporal, y reabrir tabs no ayuda.

                    No continuara hasta que pase el bloqueo o cambie la IP
                    de la maquina (fuera del alcance de esta version de
                    demostracion).

                    El bot se detiene.
                    )
                Log("Detenido por BLOQUEO POR IP (clicks " . totalClicksOK . ")")
                ExitApp
            }
            resetsBloqueo++
            Log("Etiqueta congelada -> sesion nueva (reinicio " . resetsBloqueo . "/" . maxResetsBloqueo . ")")
            ReiniciarSesionCompleta()
            cropPrevListo := false
            continue
        } else if (cropPrevListo) {
            ; hubo cambio -> sesion activa; 2 chequeos buenos seguidos limpian
            ventanasBuenas++
            if (ventanasBuenas >= 2)
                resetsBloqueo := 0
        }
        ; capturar el recorte actual (zona fresca) como baseline del proximo periodo
        zcbW := (btnW < 10) ? 200 : btnW
        zcbH := (btnH < 10) ? 60 : btnH
        CalcularZonaContador(foundX, foundY, zcbW, zcbH, lblX1, lblY1, lblX2, lblY2)
        lblW := lblX2 - lblX1
        lblH := lblY2 - lblY1
        cropPrevListo := GuardarZonaPNG(lblX1, lblY1, lblW, lblH, cropPrevFile)
    }

    ; --- pausa entre rafagas (con jitter); se sigue muestreando la actividad ---
    pausaMin := Round(est.pausa * (100 - jitterPct) / 100)
    pausaMax := Round(est.pausa * (100 + jitterPct) / 100)
    Random, pz, %pausaMin%, %pausaMax%
    if (autoAjuste) {
        tP := A_TickCount
        while (A_TickCount - tP < pz) {
            Sleep, 40
            h := HashZona(lblX1, lblY1, lblW, lblH)
            muestras++
            if (hashPrev != -1 && h != hashPrev)
                cambios++
            hashPrev := h
        }
    } else {
        Sleep, %pz%
    }

    ; --- 4) Fin de ventana -> medir actividad y auto-ajustar la estrategia ---
    if (autoAjuste && clicksVentana >= ventanaEval) {
        dt := (A_TickCount - tVentana) / 1000.0
        if (dt < 0.5)
            dt := 0.5
        tasa  := cambios / dt                              ; cambios de actividad por segundo
        ratio := (muestras > 0) ? (cambios / muestras) : 0 ; fraccion de muestras con cambio
        n := estVeces[estActual] + 1
        estVeces[estActual] := n
        estScore[estActual] := estScore[estActual] + (tasa - estScore[estActual]) / n
        Log("EVAL [" . est.nombre . "]: actividad " . Round(tasa, 1) . "/s (ratio " . Round(ratio, 2) . ") en " . Round(dt, 1) . "s, " . clicksVentana . " clicks")

        ; (la deteccion de bloqueo se hace aparte, por congelamiento del recorte)

        ; elegir la estrategia de la proxima ventana
        estActual := ElegirEstrategia(estScore, estVeces, epsilonExplor)
        mejor := MejorIdx(estScore)
        Log("Proxima estrategia: " . estrategias[estActual].nombre . " | mejor: " . estrategias[mejor].nombre . " (" . Round(estScore[mejor], 1) . "/s)")

        ; reiniciar acumuladores de la ventana
        clicksVentana := 0
        tVentana  := A_TickCount
        cambios   := 0
        muestras  := 0
        hashPrev  := -1
    }
}

Log("FIN: " . totalClicksOK . " clicks. Cerrando.")
ExitApp

; --- ESC: detiene y cierra al instante ---
; El prefijo $ fuerza el hook de teclado: evita que un `Send, {Escape}`
; del propio script (p.ej. en CapturarURL) dispare este hotkey y cierre solo.
$Escape::
    Log("Detenido por ESC (clicks " . totalClicksOK . ")")
    ExitApp
return

; --- F9: pausa / continua ---
$F9::
    pausado := !pausado
    Log(pausado ? "PAUSADO (F9 para continuar)" : "Reanudado (F9)")
return

; Bloquea mientras 'pausado' este activo (F9 lo alterna). No consume CPU.
EsperarSiPausado() {
    global pausado, tipX, tipY
    while (pausado) {
        ToolTip, PAUSADO - pulsa F9 para continuar, %tipX%, %tipY%
        Sleep, 200
    }
}


; ============================================================
;  FUNCIONES
; ============================================================

; Detecta la pantalla de verificacion humana de Cloudflare por el titulo
; de la ventana ("Just a moment..." / "Un momento" / mencion a Cloudflare).
; Solo DETECTA para pausar y avisar; el bot no resuelve el CAPTCHA.
RetoHumano(hwnd) {
    WinGetTitle, t, ahk_id %hwnd%
    if (t = "")
        return false
    return (InStr(t, "moment") || InStr(t, "Cloudflare") || InStr(t, "verify") || InStr(t, "verif") || InStr(t, "robot") || InStr(t, "attention required"))
}

; Indice de la estrategia con mejor puntaje (actividad/seg).
MejorIdx(scores) {
    mejor := 1
    Loop, % scores.Length()
        if (scores[A_Index] > scores[mejor])
            mejor := A_Index
    return mejor
}

; Elige la proxima estrategia: primero prueba cada una al menos una vez;
; luego epsilon-greedy (explora una al azar con prob. 'epsilon', si no
; explota la de mejor puntaje).
ElegirEstrategia(scores, veces, epsilon) {
    Loop, % veces.Length()
        if (veces[A_Index] = 0)
            return A_Index
    Random, r, 0.0, 1.0
    if (r < epsilon) {
        Random, k, 1, % veces.Length()
        return k
    }
    return MejorIdx(scores)
}

; Log con hora, milisegundos y delta desde la linea anterior.
Log(msg) {
    global logBuffer, lastTick, logFile
    now := A_TickCount
    delta := (lastTick = 0) ? 0 : (now - lastTick)
    lastTick := now
    FormatTime, hora,, HH:mm:ss
    linea := "[" . hora . "." . A_MSec . "] (+" . delta . " ms) " . msg
    FileAppend, %linea%`n, %logFile%
    logBuffer .= (logBuffer = "" ? "" : "`n") . linea
    StrReplace(logBuffer, "`n", "`n", nl)
    While (nl >= 9) {
        logBuffer := SubStr(logBuffer, InStr(logBuffer, "`n") + 1)
        nl--
    }
    GuiControl, LogMsg:, StatusText, %logBuffer%
}

; Publica la FASE actual en un archivo compartido; tools\grabar_demo.ahk lo
; lee y lo superpone como rotulo en el video. Solo escribe cuando cambia.
Fase(txt) {
    static ultima := ""
    if (txt = ultima)
        return
    ultima := txt
    f := A_Temp . "\click_suiza_fase.txt"
    FileDelete, %f%
    FileAppend, %txt%, %f%
}

; Activa la ventana de Edge SOLO si no esta ya activa (max 0.5 seg)
ActivarEdge(hwnd) {
    WinGet, active, ID, A
    if (active = hwnd)
        return true
    t := A_TickCount
    WinActivate, ahk_id %hwnd%
    WinWaitActive, ahk_id %hwnd%, , 0.5
    ok := (ErrorLevel = 0)
    Log("Activar Edge: " . (ok ? "OK" : "sin confirmar") . " (" . (A_TickCount - t) . " ms)")
    return ok
}

; Devuelve el hwnd de la ventana del juego en Edge (por titulo, o
; cualquier ventana visible de Edge). 'excluir' omite un hwnd concreto
; (util tras abrir una ventana nueva). 0 si no hay.
EncontrarEdge(excluir := 0) {
    WinGet, edgeList, List, ahk_exe msedge.exe
    busquedas := ["Mundial", "mucho.click", "mucho", "Clicks"]
    For i, termino in busquedas {
        Loop, %edgeList% {
            hwnd := edgeList%A_Index%
            if (hwnd = excluir)
                continue
            WinGetTitle, title, ahk_id %hwnd%
            if InStr(title, termino)
                return hwnd
        }
    }
    Loop, %edgeList% {
        hwnd := edgeList%A_Index%
        if (hwnd = excluir)
            continue
        WinGetTitle, title, ahk_id %hwnd%
        WinGet, estilo, Style, ahk_id %hwnd%
        if (title != "" && (estilo & 0x10000000))
            return hwnd
    }
    return 0
}

; Como EncontrarEdge pero SOLO por titulo del juego y excluyendo dos
; ventanas (la vieja InPrivate y la normal original). Evita agarrar por
; error la ventana normal del usuario tras un reinicio.
; Se buscan primero los terminos del juego y, como respaldo, "InPrivate":
; durante el reto de Cloudflare la pestana se titula "Just a moment..." y
; no contiene los terminos del juego, pero SIEMPRE lleva "[InPrivate]".
BuscarVentanaJuego(excl1, excl2) {
    WinGet, edgeList, List, ahk_exe msedge.exe
    busquedas := ["Mundial", "mucho.click", "mucho", "Clicks", "InPrivate", "InPrivad"]
    For i, termino in busquedas {
        Loop, %edgeList% {
            hwnd := edgeList%A_Index%
            if (hwnd = excl1 || hwnd = excl2)
                continue
            WinGetTitle, title, ahk_id %hwnd%
            if InStr(title, termino)
                return hwnd
        }
    }
    return 0
}

; Lee la URL de la barra de direcciones de Edge (Ctrl+L, Ctrl+C).
; Restaura el portapapeles. Devuelve "" si no obtuvo una URL http.
CapturarURL(hwnd) {
    ActivarEdge(hwnd)
    clipSaved := ClipboardAll
    Clipboard := ""
    Send, ^l
    Sleep, 150
    Send, ^c
    ClipWait, 1
    url := Clipboard
    Send, {Escape}
    Clipboard := clipSaved
    url := Trim(url)
    if (!InStr(url, "http"))
        return ""
    return url
}

; Zona donde aparece la etiqueta "+1 xN" (encima y alrededor del boton)
CalcularZonaContador(fx, fy, w, h, ByRef lx1, ByRef ly1, ByRef lx2, ByRef ly2) {
    lx1 := fx - Round(w * 0.5)
    ly1 := fy - Round(h * 2.0)
    lx2 := fx + w + Round(w * 0.5)
    ly2 := fy + h
    if (lx1 < 0)
        lx1 := 0
    if (ly1 < 0)
        ly1 := 0
    if (lx2 > A_ScreenWidth)
        lx2 := A_ScreenWidth
    if (ly2 > A_ScreenHeight)
        ly2 := A_ScreenHeight
}

; Hash de una zona de pantalla: la captura en una sola pasada con GDI
; (BitBlt) y suma un muestreo de sus bytes (~30 ms). Comparar dos hashes
; dice si la zona cambio (hubo animacion) o quedo estatica.
HashZona(x, y, w, h) {
    if (w < 1 || h < 1)
        return 0
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", w, "Int", h, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcScreen, "Int", x, "Int", y, "UInt", 0x00CC0020)
    VarSetCapacity(bi, 40, 0)
    NumPut(40, bi, 0, "UInt")
    NumPut(w, bi, 4, "Int")
    NumPut(-h, bi, 8, "Int")     ; top-down
    NumPut(1, bi, 12, "UShort")
    NumPut(32, bi, 14, "UShort") ; 32 bpp
    NumPut(0, bi, 16, "UInt")    ; BI_RGB
    sizeBits := w * h * 4
    VarSetCapacity(bits, sizeBits, 0)
    DllCall("GetDIBits", "Ptr", hdcMem, "Ptr", hbm, "UInt", 0, "UInt", h, "Ptr", &bits, "Ptr", &bi, "UInt", 0)
    sum := 0
    p := 0
    While (p < sizeBits) {
        sum := Mod(sum + NumGet(bits, p, "UInt"), 4294967296)
        p += 32
    }
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
    return sum
}

; Guarda una zona de pantalla a PNG usando GDI+ (nativo, sin procesos
; externos). AHK es DPI-aware, asi que captura pixeles fisicos igual que
; ImageSearch. Devuelve true si se guardo.
GuardarZonaPNG(x, y, w, h, archivo) {
    if (w < 1 || h < 1)
        return false
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", w, "Int", h, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcScreen, "Int", x, "Int", y, "UInt", 0x00CC0020)
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    pBitmap := 0
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "PtrP", pBitmap)
    VarSetCapacity(clsid, 16, 0)
    DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", &clsid)  ; encoder PNG
    ret := 1
    if (pBitmap) {
        FileDelete, %archivo%
        ret := DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBitmap, "WStr", archivo, "Ptr", &clsid, "Ptr", 0)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    }
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
    return (ret = 0)
}

; Reinicia la sesion y vuelve a localizar el boton. Reintenta mientras
; la pagina InPrivate termina de cargar/renderizar (hasta ~12 s), y
; resuelve pruebas si aparecen. Solo si tras todo eso no aparece, avisa.
ReiniciarSesionCompleta() {
    global edgeHwnd, esInPrivate, gameURL, refBtn, tolerance
    global foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2, posFile, imgBoton, botonUbicado
    Fase("Renovando sesion (InPrivate limpia)")
    if (!ResetSesion(edgeHwnd, esInPrivate, gameURL)) {
        botonUbicado := false
        return false
    }
    Log("Buscando el boton en la sesion nueva...")
    r := {ok: false}
    Loop, 12 {   ; ~12 intentos con espera: cubre carga + render
        ActivarEdge(edgeHwnd)
        r := BuscarBoton(refBtn, tolerance, edgeHwnd)
        if (r.ok)
            break
        ; puede haber prueba (penalti/bandera) o cookies/carga en curso
        if (ManejarPenalti(edgeHwnd) || ManejarPruebaBandera(edgeHwnd)) {
            r := BuscarBoton(refBtn, tolerance, edgeHwnd)
            if (r.ok)
                break
        }
        Sleep, 1000
    }
    if (r.ok) {
        foundX := r.x
        foundY := r.y
        CalcularZona(foundX, foundY, btnW, btnH, zx1, zy1, zx2, zy2)
        GuardarPos(posFile, foundX, foundY, imgBoton)
        botonUbicado := true
        Log("Boton relocalizado tras reinicio en " . foundX . "," . foundY)
        return true
    }
    botonUbicado := false
    Log("AVISO: no ubique el boton tras el reinicio (la pagina no cargo o hay verificacion de Cloudflare). No clickeo a ciegas; el bot avisara si hay que verificar.")
    return false
}

; Detecta la pantalla de bloqueo del sitio (images\bloqueo.png) dentro
; de la ventana de Edge. Devuelve true si esta presente.
ManejarBloqueo(edgeHwnd) {
    global bloqueoRef, tolBloqueo
    if (!IsObject(bloqueoRef))
        return false
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    det := bloqueoRef.det
    t := A_TickCount
    ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tolBloqueo% %det%
    hit := (ErrorLevel = 0)
    Log("Bloqueo chequeo: " . (hit ? "BLOQUEADO -> reiniciar" : "no") . " (" . (A_TickCount - t) . " ms)")
    return hit
}

; Reinicia la sesion abriendo una ventana InPrivate LIMPIA con el juego.
; Si ya estabamos en InPrivate, cierra esa ventana primero para terminar
; la sesion privada (y borrar sus cookies) antes de abrir la nueva.
; La ventana normal original del usuario NUNCA se cierra.
; Actualiza edgeHwnd y esInPrivate por referencia. Devuelve true si ok.
ResetSesion(ByRef edgeHwnd, ByRef esInPrivate, url) {
    global esperaCargaReset, ventanaOriginal
    if (url = "") {
        Log("Reinicio abortado: no hay URL")
        return false
    }
    Log("=== REINICIO DE SESION (InPrivate) ===")
    oldHwnd := edgeHwnd
    if (esInPrivate) {
        WinClose, ahk_id %oldHwnd%
        WinWaitClose, ahk_id %oldHwnd%, , 3
        Sleep, 700   ; dar tiempo a Edge a cerrar la sesion privada (borra cookies)
    }
    ; --start-maximized: que la ventana nueva tenga el MISMO tamano que la
    ; original, para que el layout responsive (y el boton) coincida con la
    ; imagen de referencia; si no, ImageSearch no lo encuentra por diferencia
    ; de escala. Captura las imagenes con la ventana MAXIMIZADA.
    Run, msedge.exe -inprivate --start-maximized "%url%",, UseErrorLevel, nuevoPid
    if (ErrorLevel = "ERROR") {
        Log("ERROR: no pude lanzar 'msedge.exe -inprivate'. Reinicio DESACTIVADO.")
        return false
    }
    ; esperar la NUEVA ventana del juego, excluyendo la vieja y la normal
    ; original (para no reactivar por error la ventana normal del usuario)
    nuevo := 0
    Loop, 40 {   ; hasta ~10 seg
        Sleep, 250
        h := BuscarVentanaJuego(oldHwnd, ventanaOriginal)
        if (h != 0) {
            nuevo := h
            break
        }
    }
    if (nuevo = 0) {
        Log("ERROR: no aparecio la ventana InPrivate tras el reinicio")
        return false
    }
    edgeHwnd := nuevo
    esInPrivate := true
    WinMaximize, ahk_id %nuevo%   ; asegurar tamano identico a la captura
    ActivarEdge(edgeHwnd)
    Log("Sesion InPrivate nueva lista (hwnd " . nuevo . "); esperando carga...")
    Sleep, %esperaCargaReset%
    return true
}

; Rectangulo de la ventana de Edge, recortado a la pantalla
RectEdge(hwnd, ByRef x1, ByRef y1, ByRef x2, ByRef y2) {
    WinGetPos, eX, eY, eW, eH, ahk_id %hwnd%
    x1 := (eX > 0) ? eX : 0
    y1 := (eY > 0) ? eY : 0
    x2 := eX + eW
    y2 := eY + eH
    if (x2 > A_ScreenWidth)
        x2 := A_ScreenWidth
    if (y2 > A_ScreenHeight)
        y2 := A_ScreenHeight
}

; Prepara el recorte de deteccion de una imagen: lo genera si falta
; o si la imagen fuente cambio. Devuelve:
; {ok, img, det, dx, dy, w, h, dw, dh}
;   img = imagen completa | det = recorte | dx,dy = desfase del recorte
;   w,h = tamano imagen completa | dw,dh = tamano recorte
PrepararDet(img) {
    SplitPath, img, nombreImg, dir, , base
    det  := dir . "\" . base . "_det.png"
    info := dir . "\" . base . "_det.ini"
    necesita := (!FileExist(det) || !FileExist(info))
    if (!necesita) {
        FileGetTime, tImg, %img%, M
        FileGetTime, tDet, %det%, M
        necesita := (tImg > tDet)
    }
    if (necesita) {
        t := A_TickCount
        okGen := GenerarDet(img, det, info)
        Log("Recorte deteccion " . nombreImg . ": " . (okGen ? "generado" : "FALLO") . " (" . (A_TickCount - t) . " ms)")
        if (!okGen)
            return {ok: false}
    }
    FileRead, txt, %info%
    partes := StrSplit(txt, "`n", "`r")
    w := 0
    h := 0
    TamanoImagen(img, w, h)
    dw := 0
    dh := 0
    TamanoImagen(det, dw, dh)
    if (w = 0 || dw = 0)
        return {ok: false}
    return {ok: true, img: img, det: det, dx: partes[1] + 0, dy: partes[2] + 0, w: w, h: h, dw: dw, dh: dh}
}

; Genera el recorte de deteccion: recorta la imagen desde su primer
; pixel DISTINTIVO (algun canal > 180: blanco, texto verde, rojo de
; bandera...) y guarda el desfase (dx, dy) en el .ini asociado.
GenerarDet(imgIn, imgOut, infoOut) {
    psFile := A_Temp . "\gen_det.ps1"
    FileDelete, %psFile%
    ps := "param([string]$src, [string]$out, [string]$info)`n"
    ps .= "Add-Type -AssemblyName System.Drawing`n"
    ps .= "$b = New-Object System.Drawing.Bitmap($src)`n"
    ps .= "$fx = -1`n$fy = -1`n"
    ps .= "for ($y = 0; $y -lt $b.Height -and $fx -lt 0; $y++) {`n"
    ps .= "  for ($x = 0; $x -lt $b.Width; $x++) {`n"
    ps .= "    $c = $b.GetPixel($x, $y)`n"
    ps .= "    if ($c.R -gt 180 -or $c.G -gt 180 -or $c.B -gt 180) { $fx = $x; $fy = $y; break }`n"
    ps .= "  }`n"
    ps .= "}`n"
    ps .= "if ($fx -lt 0) { $fx = 0; $fy = 0 }`n"
    ps .= "$w = [Math]::Min(160, $b.Width - $fx)`n"
    ps .= "$h = [Math]::Min(36, $b.Height - $fy)`n"
    ps .= "$r = New-Object System.Drawing.Rectangle($fx, $fy, $w, $h)`n"
    ps .= "$crop = $b.Clone($r, $b.PixelFormat)`n"
    ps .= "$crop.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)`n"
    ps .= "$crop.Dispose()`n$b.Dispose()`n"
    ps .= "Set-Content -Path $info -Value $fx -Encoding ascii`n"
    ps .= "Add-Content -Path $info -Value $fy -Encoding ascii`n"
    FileAppend, %ps%, %psFile%
    RunWait, powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%psFile%" -src "%imgIn%" -out "%imgOut%" -info "%infoOut%",, Hide
    return FileExist(imgOut) && FileExist(infoOut)
}

; Busqueda instantanea del RECORTE alrededor de la ultima posicion
; conocida de la imagen completa. Devuelve {ok, x, y} (posicion de la
; imagen completa). Oculta el log solo si tapa la region.
BuscarRapido(ref, tol, x, y) {
    global hLogWin
    ex := x + ref.dx
    ey := y + ref.dy
    rx1 := (ex - 60 > 0) ? ex - 60 : 0
    ry1 := (ey - 60 > 0) ? ey - 60 : 0
    rx2 := ex + ref.dw + 60
    ry2 := ey + ref.dh + 60
    oculto := false
    WinGetPos, lx, ly, lw, lh, ahk_id %hLogWin%
    if (lx != "" && rx1 < lx + lw && rx2 > lx && ry1 < ly + lh && ry2 > ly) {
        Gui, LogMsg:Hide
        ToolTip
        Sleep, 40
        oculto := true
    }
    det := ref.det
    t := A_TickCount
    ImageSearch, fx, fy, %rx1%, %ry1%, %rx2%, %ry2%, *%tol% %det%
    encontrado := (ErrorLevel = 0)
    if (oculto)
        Gui, LogMsg:Show, NoActivate
    Log("Busqueda rapida: " . (encontrado ? "OK" : "fallo") . " (" . (A_TickCount - t) . " ms)")
    if (!encontrado)
        return {ok: false}
    return {ok: true, x: fx - ref.dx, y: fy - ref.dy}
}

; Escaneo del RECORTE en toda la ventana de Edge (milisegundos gracias
; al anclaje blanco). Devuelve {ok, x, y} de la imagen completa.
BuscarBoton(ref, tol, edgeHwnd) {
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    Gui, LogMsg:Hide
    ToolTip
    Sleep, 40
    det := ref.det
    t := A_TickCount
    ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol% %det%
    err := ErrorLevel
    ; reintento unico con mas tolerancia si no lo encontro (no si hubo error 2)
    if (err = 1) {
        tol2 := tol + 40
        ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol2% %det%
        err := ErrorLevel
    }
    dur := A_TickCount - t
    encontrado := (err = 0)
    Gui, LogMsg:Show, NoActivate
    estado := encontrado ? "OK" : (err = 2 ? "ERROR busqueda (region/imagen)" : "no esta")
    Log("Escaneo boton: " . estado . " (" . dur . " ms)")
    if (!encontrado)
        return {ok: false}
    return {ok: true, x: fx - ref.dx, y: fy - ref.dy}
}

; Prueba del PENALTI:
; 1) Detecta la porteria con su RECORTE: mini-region cacheada primero,
;    y si no hay cache un pase de la ventana (milisegundos). Si no
;    esta, return false de inmediato.
; 2) Si esta: click aleatorio (Random) en una de las TRES areas
;    (izquierda / centro donde el guante / derecha) hasta superarla.
ManejarPenalti(edgeHwnd) {
    global penaltiRef, tolPenalti, esperaPenalti, maxIntentosPenalti
    global penX, penY, posFile
    if (!IsObject(penaltiRef))
        return false
    pw := penaltiRef.w
    ph := penaltiRef.h
    dw := penaltiRef.dw
    dh := penaltiRef.dh
    ddx := penaltiRef.dx
    ddy := penaltiRef.dy
    det := penaltiRef.det

    ; --- ¿esta la prueba? ---
    encontrado := false
    fx := 0
    fy := 0
    if (penX != "") {
        ex := penX + ddx
        ey := penY + ddy
        rx1 := (ex - 40 > 0) ? ex - 40 : 0
        ry1 := (ey - 40 > 0) ? ey - 40 : 0
        rx2 := ex + dw + 40
        ry2 := ey + dh + 40
        t := A_TickCount
        ImageSearch, fx, fy, %rx1%, %ry1%, %rx2%, %ry2%, *%tolPenalti% %det%
        encontrado := (ErrorLevel = 0)
        Log("Penalti chequeo rapido: " . (encontrado ? "PRESENTE" : "no") . " (" . (A_TickCount - t) . " ms)")
    }
    if (!encontrado) {
        x1 := 0
        y1 := 0
        x2 := 0
        y2 := 0
        RectEdge(edgeHwnd, x1, y1, x2, y2)
        t := A_TickCount
        ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tolPenalti% %det%
        encontrado := (ErrorLevel = 0)
        Log("Penalti escaneo: " . (encontrado ? "PRESENTE" : "no esta") . " (" . (A_TickCount - t) . " ms)")
    }
    if (!encontrado)
        return false
    Fase("Reto: PENALTI")

    ; posicion de la porteria completa a partir del recorte
    px := fx - ddx
    py := fy - ddy
    penX := px
    penY := py
    IniWrite, %penX%, %posFile%, penalti, x
    IniWrite, %penY%, %posFile%, penalti, y

    ; --- patear: click aleatorio entre las tres areas ---
    intentos := 0
    While (intentos < maxIntentosPenalti) {
        intentos++
        Random, cual, 1, 3
        areaX := px + Round(pw * ((cual = 1) ? 0.17 : ((cual = 2) ? 0.50 : 0.83)))
        areaY := py + Round(ph * 0.55)
        Random, rx, -10, 10
        Random, ry, -10, 10
        cx := areaX + rx
        cy := areaY + ry
        Click, %cx%, %cy%
        Log("Penal #" . intentos . ": tiro " . ((cual = 1) ? "IZQUIERDA" : ((cual = 2) ? "CENTRO" : "DERECHA")))
        Sleep, %esperaPenalti%
        ; re-chequeo instantaneo en la mini-region
        ex := px + ddx
        ey := py + ddy
        rx1 := (ex - 40 > 0) ? ex - 40 : 0
        ry1 := (ey - 40 > 0) ? ey - 40 : 0
        rx2 := ex + dw + 40
        ry2 := ey + dh + 40
        ImageSearch, nfx, nfy, %rx1%, %ry1%, %rx2%, %ry2%, *%tolPenalti% %det%
        if ErrorLevel {
            Log("PENALTI superado tras " . intentos . " intento(s)")
            Sleep, 1000
            return true
        }
        px := nfx - ddx
        py := nfy - ddy
    }
    Log("Penalti: tope de " . maxIntentosPenalti . " intentos alcanzado")
    return true
}

; Prueba "QUE SELECCION ES": detecta el reto y, si RECONOCE el pais pedido
; (por una linea aprendida), clickea su bandera directo. Si no lo reconoce,
; lo resuelve por recorrido secuencial (un clic errado solo hace shake, no
; re-baraja) y APRENDE el par (imagen de la linea <-> bandera correcta) para
; reconocerlo la proxima vez. Tras ~16 retos distintos, siempre 1 clic.
ManejarPruebaBandera(edgeHwnd) {
    global quizRef, tolBandera, tolNombre, esperaBandera, maxIntentosBandera
    global quizX, quizY, posFile, quizGeo, aprendidas, dirApre
    if (!IsObject(quizRef))
        return false
    det := quizRef.det
    dw := quizRef.dw
    dh := quizRef.dh

    ; --- ¿esta la prueba? (cache rapido -> escaneo completo) ---
    encontrado := false
    fx := 0
    fy := 0
    if (quizX != "") {
        ex := quizX + quizRef.dx
        ey := quizY + quizRef.dy
        rx1 := (ex - 40 > 0) ? ex - 40 : 0
        ry1 := (ey - 40 > 0) ? ey - 40 : 0
        rx2 := ex + dw + 40
        ry2 := ey + dh + 40
        ImageSearch, fx, fy, %rx1%, %ry1%, %rx2%, %ry2%, *%tolBandera% %det%
        encontrado := (ErrorLevel = 0)
    }
    if (!encontrado) {
        gx1 := 0
        gy1 := 0
        gx2 := 0
        gy2 := 0
        RectEdge(edgeHwnd, gx1, gy1, gx2, gy2)
        t := A_TickCount
        ImageSearch, fx, fy, %gx1%, %gy1%, %gx2%, %gy2%, *%tolBandera% %det%
        encontrado := (ErrorLevel = 0)
        Log("Prueba bandera escaneo: " . (encontrado ? "PRESENTE" : "no esta") . " (" . (A_TickCount - t) . " ms)")
    }
    if (!encontrado)
        return false
    Fase("Reto de banderas: que seleccion es?")

    ; posicion del card y geometria de los 3 slots
    hx := fx - quizRef.dx
    hy := fy - quizRef.dy
    quizX := hx
    quizY := hy
    IniWrite, %quizX%, %posFile%, quiz, x
    IniWrite, %quizY%, %posFile%, quiz, y
    CalcularSlotsQuiz(hx, hy, posX1, posX2, posX3, posY)

    ; region de la linea "Toca la bandera de X" (clave de aprendizaje)
    lineaX1 := hx + Round(quizRef.w * 0.08)
    lineaY1 := hy + Round(quizRef.h * 0.36)
    lineaW  := Round(quizRef.w * 0.84)
    lineaH  := Round(quizRef.h * 0.18)
    ; region de busqueda (algo mas amplia, tolera desplazamientos)
    lsX1 := (lineaX1 - 15 > 0) ? lineaX1 - 15 : 0
    lsY1 := (lineaY1 - 15 > 0) ? lineaY1 - 15 : 0
    lsX2 := lineaX1 + lineaW + 15
    lsY2 := lineaY1 + lineaH + 15
    ; region que abarca los 3 slots (donde buscar la bandera)
    slotsX1 := (posX1 - 70 > 0) ? posX1 - 70 : 0
    slotsY1 := (posY - 55 > 0) ? posY - 55 : 0
    slotsX2 := posX3 + 70
    slotsY2 := posY + 55

    ; --- 1) ¿reconozco el pais pedido? -> click DIRECTO a su bandera ---
    reconocido := false
    For i, a in aprendidas {
        nomFile := a.nom
        ImageSearch, lnx, lny, %lsX1%, %lsY1%, %lsX2%, %lsY2%, *%tolNombre% %nomFile%
        if (ErrorLevel = 0) {
            reconocido := true
            Fase("Reto de banderas: RECONOCIDA (clic directo)")
            flagFile := a.flag
            ImageSearch, bfx, bfy, %slotsX1%, %slotsY1%, %slotsX2%, %slotsY2%, *%tolBandera% %flagFile%
            if (ErrorLevel = 0) {
                cx := bfx + a.fw // 2
                cy := bfy + a.fh // 2
                Random, rx, -8, 8
                Random, ry, -8, 8
                cx += rx
                cy += ry
                Click, %cx%, %cy%
                Log("Reto RECONOCIDO (aprendida #" . i . "): click directo en la bandera")
                Sleep, %esperaBandera%
                if (!RetoBanderaSigue(edgeHwnd, det, tolBandera, nfx, nfy)) {
                    Log("PRUEBA DE BANDERA superada (reconocida)")
                    Sleep, 800
                    return true
                }
                Log("Reconocida pero no cerro; paso a recorrido secuencial")
            } else {
                Log("Linea reconocida pero su bandera no aparece; recorrido secuencial")
            }
            break
        }
    }

    ; --- 2) No reconocido: capturar la linea y las 3 banderas ANTES de
    ;        clickear, para poder aprender el par al acertar ---
    okCap := false
    if (!reconocido) {
        Fase("Reto de banderas: aprendiendo...")
        tKey := dirApre . "\_tmp_nombre.png"
        tF1  := dirApre . "\_tmp_flag1.png"
        tF2  := dirApre . "\_tmp_flag2.png"
        tF3  := dirApre . "\_tmp_flag3.png"
        fcw := 84
        fch := 68
        okCap := GuardarZonaPNG(lineaX1, lineaY1, lineaW, lineaH, tKey)
        GuardarZonaPNG(posX1 - fcw // 2, posY - 19, fcw, fch, tF1)
        GuardarZonaPNG(posX2 - fcw // 2, posY - 19, fcw, fch, tF2)
        GuardarZonaPNG(posX3 - fcw // 2, posY - 19, fcw, fch, tF3)
    }

    ; --- 3) Recorrido secuencial hasta que el reto cierre ---
    intentos := 0
    While (intentos < maxIntentosBandera) {
        intentos++
        idx := Mod(intentos - 1, 3) + 1
        cx := (idx = 1) ? posX1 : ((idx = 2) ? posX2 : posX3)
        cy := posY
        Random, rx, -12, 12
        Random, ry, -10, 10
        cx += rx
        cy += ry
        Click, %cx%, %cy%
        Log("Prueba #" . intentos . ": click slot " . ((idx = 1) ? "IZQUIERDA" : ((idx = 2) ? "CENTRO" : "DERECHA")))
        Sleep, %esperaBandera%

        if (!RetoBanderaSigue(edgeHwnd, det, tolBandera, nfx, nfy)) {
            ; superada: la bandera del slot 'idx' era la correcta -> aprender
            if (okCap && !reconocido && aprendidas.Length() < 16) {
                n := aprendidas.Length() + 1
                nf := dirApre . "\nombre_" . n . ".png"
                ff := dirApre . "\bandera_" . n . ".png"
                srcF := (idx = 1) ? tF1 : ((idx = 2) ? tF2 : tF3)
                FileCopy, %tKey%, %nf%, 1
                FileCopy, %srcF%, %ff%, 1
                fw := 0
                fh := 0
                TamanoImagen(ff, fw, fh)
                aprendidas.Push({nom: nf, flag: ff, fw: fw, fh: fh})
                Log("Bandera APRENDIDA (" . aprendidas.Length() . "/16)")
            }
            Log("PRUEBA DE BANDERA superada tras " . intentos . " intento(s)")
            Sleep, 800
            return true
        }
        ; sigue presente -> refrescar posicion del card (el shake pudo moverlo)
        hx := nfx - quizRef.dx
        hy := nfy - quizRef.dy
        CalcularSlotsQuiz(hx, hy, posX1, posX2, posX3, posY)
    }
    Log("Prueba bandera: tope de " . maxIntentosBandera . " intentos")
    return true
}

; Calcula los centros de los 3 slots de bandera a partir de la esquina del
; card (hx, hy): usa la geometria medida (quizGeo) o proporciones tipicas.
CalcularSlotsQuiz(hx, hy, ByRef posX1, ByRef posX2, ByRef posX3, ByRef posY) {
    global quizRef, quizGeo
    if (IsObject(quizGeo)) {
        posY := hy + quizGeo.fy
        posX1 := hx + quizGeo.xs[1]
        posX2 := hx + quizGeo.xs[2]
        posX3 := hx + quizGeo.xs[3]
    } else {
        posY := hy + Round(quizRef.h * 0.67)
        posX1 := hx + Round(quizRef.w * 0.32)
        posX2 := hx + Round(quizRef.w * 0.50)
        posX3 := hx + Round(quizRef.w * 0.68)
    }
}

; ¿Sigue el reto de banderas en pantalla? Escaneo COMPLETO con doble
; confirmacion (evita falsos negativos por la animacion de shake/cierre).
; Devuelve true si sigue presente y deja su posicion en fx/fy.
RetoBanderaSigue(edgeHwnd, det, tol, ByRef fx, ByRef fy) {
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol% %det%
    if (ErrorLevel = 0)
        return true
    Sleep, 300
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol% %det%
    return (ErrorLevel = 0)
}

; Mide la fila de banderas dentro de la captura del panel del quiz
; usando medir_slots.ps1 (banda brillante mas alta + 3 grupos de
; columnas). Guarda n / fy / x1..xn en <base>_geo.ini y auto-regenera
; si la captura cambia. Devuelve {ok, fy, xs}.
PrepararGeoQuiz(img) {
    SplitPath, img, , dir, , base
    info := dir . "\" . base . "_geo.ini"
    psScript := A_ScriptDir . "\tools\medir_slots.ps1"
    necesita := !FileExist(info)
    if (!necesita) {
        FileGetTime, tImg, %img%, M
        FileGetTime, tInfo, %info%, M
        necesita := (tImg > tInfo)
    }
    if (necesita && FileExist(psScript))
        RunWait, powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%psScript%" -src "%img%" -info "%info%",, Hide
    if (!FileExist(info))
        return {ok: false}
    FileRead, txt, %info%
    p := StrSplit(txt, "`n", "`r")
    n := p[1] + 0
    if (n < 3)
        return {ok: false}
    xs := []
    Loop, 3
        xs.Push(p[2 + A_Index] + 0)
    return {ok: true, fy: p[2] + 0, xs: xs}
}

; Guarda la posicion encontrada para el arranque instantaneo siguiente
GuardarPos(archivo, x, y, ruta) {
    IniWrite, %x%, %archivo%, boton, x
    IniWrite, %y%, %archivo%, boton, y
    IniWrite, %ruta%, %archivo%, boton, ruta
}

; Rectangulo interior del boton para los clicks aleatorios
CalcularZona(fx, fy, w, h, ByRef zx1, ByRef zy1, ByRef zx2, ByRef zy2) {
    if (w >= 20 && h >= 20) {
        mX := Round(w * 0.25)
        mY := Round(h * 0.25)
        zx1 := fx + mX
        zx2 := fx + w - mX
        zy1 := fy + mY
        zy2 := fy + h - mY
    } else {
        cx := fx + w // 2
        cy := fy + h // 2
        zx1 := cx - 8
        zx2 := cx + 8
        zy1 := cy - 8
        zy2 := cy + 8
    }
}

; Ancho/alto de una imagen
TamanoImagen(ruta, ByRef w, ByRef h) {
    w := 0
    h := 0
    hbm := LoadPicture(ruta)
    if (!hbm)
        return
    tam := (A_PtrSize = 8) ? 32 : 24
    VarSetCapacity(bm, tam, 0)
    DllCall("GetObject", "Ptr", hbm, "Int", tam, "Ptr", &bm)
    w := NumGet(bm, 4, "Int")
    h := NumGet(bm, 8, "Int")
    DllCall("DeleteObject", "Ptr", hbm)
}
