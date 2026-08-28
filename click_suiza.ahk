; ============================================================
;  Mundial de Clicks - Auto Clicker (vota por Suiza)
;  AutoHotkey v1.1 | https://mucho.click | navegador: Microsoft Edge
;
;  ALCANCE: ejercicio educativo de automatizacion de UI para el reto
;  PUBLICO Y CONSENTIDO de midudev. Automatiza la interfaz como un
;  usuario muy rapido. NO hace flooding distribuido ni DoS, y NO
;  resuelve CAPTCHAs de terceros (ante Cloudflare se pausa y avisa).
;  Licencia MIT. Usalo bajo tu responsabilidad.
;
;  Imagenes de referencia (capturar con capturar_suiza.ahk, con la
;  ventana MAXIMIZADA):
;    images\suiza_btn.png       -> celda/boton del pais a votar
;    images\penalti.png         -> porteria de la prueba de penalti
;    images\prueba_bandera.png  -> CARD COMPLETO del reto de banderas
;                                  (encabezado + fila de las 3 banderas)
;
;  Funcionalidad:
;  - Arranca sin confirmacion y recuerda la ultima posicion del boton
;  - Clicks humanizados (posicion e intervalo aleatorios)
;  - Auto-ajuste: prueba rafagas corta/media/larga (1-4 / 20-30 / 50-70)
;    y, midiendo la actividad del contador "+1 xN", explota la mas
;    efectiva (bandit epsilon-greedy cada 'ventanaEvalMs' ms)
;  - Resuelve el PENALTI (tiro entre 3 areas)
;  - Reto de banderas: reconoce el pais pedido y clickea su bandera; si no
;    lo conoce lo resuelve por recorrido y APRENDE el par para la proxima
;  - Sesion InPrivate: abre una si no hay y la renueva al bloquearse
;  - Si el bloqueo persiste tras renovar la sesion (bloqueo por IP), avisa
;    y se detiene (esta version de demo no cambia la IP)
;  - Deteccion por recorte anclado en pixel SATURADO (*_det.png)
;  - Log con tiempos en click_suiza.log y en pantalla
;
;  Atajos (ESC / F8 / Shift+F8 / F10-F12 solo con Edge activo):
;    ESC          detiene y cierra          Ctrl+Alt+Esc  igual, desde cualquier ventana
;    F9           pausa / reanuda (global)  F8            re-marca el boton a mano (x2)
;    Shift+F8     cancela un marcado a medias
;    F10          fuerza re-escaneo (retos Y boton)
;    F11          alterna el auto-ajuste    F12           vuelca estadisticas al log
;
;  El marcado con F8 son DOS pulsaciones (esquina superior-izquierda e
;  inferior-derecha): tienen que distar al menos 20 px y no pasar de 20 s
;  entre una y otra, o el marcado se descarta. Un marcado completo APAGA la
;  reubicacion por imagen: para volver al modo automatico, reinicia el script.
;  F10 en modo imagen deja el boton "sin ubicar", asi que el bot no clickea
;  hasta volver a encontrarlo (politica de no clicar a ciegas).
;
;  Linea de comandos:
;    --dry-run    detecta, decide y registra SIN emitir ningun clic. Tampoco
;                 gestiona la sesion: no lee la URL (usa el portapapeles), no
;                 abre InPrivate y no reinicia sesiones por congelamiento.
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
;  ESTADO COMPARTIDO (super-globales)
;
;  Un 'global' fuera de toda funcion hace SUPER-GLOBAL a lo que
;  declara: visible y escribible desde cualquier funcion sin volver
;  a declararlo. Eso elimina de raiz el fallo mas silencioso de
;  AHK v1 -- olvidar un nombre en la cabecera 'global' de una
;  funcion no da ningun error: crea una variable LOCAL vacia y la
;  funcion se comporta mal sin decir nada.
;
;  Se prefirio esto a agrupar el estado en un objeto porque en v1
;  los campos de objeto no pueden ser OutputVar de un comando
;  (ImageSearch, WinGetPos, IniRead...) ni pasarse a un parametro
;  ByRef, y obligan a forzar expresion con '% ' en cada comando
;  legacy. Redeclarar una super-global con 'global' dentro de una
;  funcion sigue siendo legal, asi que las cabeceras existentes en
;  lib\ no estorban.
;
;  INVARIANTE: este bloque va ARRIBA, antes de que se DEFINA
;  cualquier funcion. La condicion de super-global es TEXTUAL, no
;  temporal: por eso todos los #Include estan al final del fichero.
; ============================================================
global cfgFile
global jitterPct, tolBoton, intraClick, maxClicksTotal, paisObjetivo
global autoAjuste, ventanaEvalMs, epsilonExplor, alfaScore
global clicksPorCheck, tolCrop, maxResetsBloqueo
global tolPenalti, tolPenaltiEscaneo, esperaPenalti, maxIntentosPenalti
global tolBandera, tolNombre, esperaBandera, maxIntentosBandera, maxAprendidas
global resetActivo, urlJuego, esperaCargaReset
global panelInvisibleParaCaptura, nivelLog, dryRun
global vsX, vsY, vsW, vsH
global pausado, modoManual, modoImagen, reubicarYa, marcaF8X, marcaF8Y, marcaF8T
global posFile, penaltiImg, pruebaBanderaImg, imgBoton, dirApre
global logFile, logPrev, logBuffer, logHandle, logLineas, lastTick, tInicio
global hLogWin, logX, logY, tipX, tipY, gdipToken
global edgeHwnd, esInPrivate, gameURL, ventanaOriginal
global refBtn, penaltiRef, quizRef, quizGeo, aprendidas
global penX, penY, quizX, quizY
global btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2
global totalClicksOK, botonUbicado
global cropPrevFile, cropPrevListo, cpX, cpY, cpW, cpH
global congeladosSeguidos, chequeosInvalidos, resetsBloqueo, ventanasBuenas
global fallosReubic, quietas, iterSinEscaneo, tHash, tTip, ventanasTotales, hashPrev
global btnSello, avisoTapado
global esperasSinBoton
global estrategias, estScore, estVeces, estActual

; ============================================================
;  CONFIGURACION
;  Todo valor se puede sobreescribir desde config.ini (ver
;  config.ini.ejemplo). Si el fichero no existe, IniRead devuelve
;  el DEFECTO de aqui: el arranque sigue siendo inmediato y sin
;  ninguna interaccion. Los defectos viven SOLO en este fichero;
;  el script nunca escribe config.ini.
; ============================================================
cfgFile := A_ScriptDir . "\config.ini"

; --- Clicks ---
jitterPct       := CfgNum("clicks", "jitterPct", 35)       ; variacion aleatoria de los delays en %
tolBoton        := CfgNum("clicks", "tolBoton", 50)        ; tolerancia ImageSearch del boton (0-255)
intraClick      := CfgNum("clicks", "intraClick", 35)      ; ms entre clicks dentro de una rafaga
maxClicksTotal  := CfgNum("clicks", "maxClicksTotal", 0)   ; tope total (0 = infinito; ESC detiene)
paisObjetivo    := Cfg("clicks", "paisObjetivo", "Suiza")  ; pais que se vota (solo para mostrar)

; clamp obligatorio: una tolerancia fuera de 0-255 hace fallar ImageSearch
if (tolBoton < 0)
    tolBoton := 0
if (tolBoton > 255)
    tolBoton := 255

; --- Auto-ajuste adaptativo (bandit) de la estrategia de clicks ---
; La ventana de evaluacion se mide en TIEMPO, no en clicks: con ventana por
; clicks, explorar la rafaga corta costaba 143,9 s y explotar la media 54,8 s,
; o sea 2,6x mas tiempo en el brazo malo que en el bueno, justo al reves de lo
; que interesa. La puntuacion es clicks/s * fraccion-de-tiempo-con-animacion,
; que es invariante a la densidad de muestreo (la metrica anterior media sobre
; todo densidad: el ratio cambiaba +7% pero la puntuacion +95%).
autoAjuste      := CfgBool("autoajuste", "autoAjuste", true)
ventanaEvalMs   := CfgNum("autoajuste", "ventanaEvalMs", 30000)  ; ms por ventana de evaluacion
epsilonExplor   := CfgNum("autoajuste", "epsilonExplor", 0.25)   ; prob. inicial de explorar (decae)
alfaScore       := CfgNum("autoajuste", "alfaScore", 0.35)       ; descuento de la media movil

; --- Deteccion de bloqueo por CONGELAMIENTO de la etiqueta ---
; Cada 'clicksPorCheck' clicks se compara (ImageSearch) un recorte de la zona
; de la etiqueta "+1 xN" contra el del periodo anterior. Si es IGUAL DOS VECES
; SEGUIDAS, la etiqueta no cambio = contador congelado = bloqueo. La exigencia
; de persistencia evita el falso positivo de un unico chequeo sobre una zona
; que es mayoritariamente fondo estatico.
clicksPorCheck  := CfgNum("bloqueo", "clicksPorCheck", 100)
tolCrop         := CfgNum("bloqueo", "tolCrop", 15)
maxResetsBloqueo := CfgNum("bloqueo", "maxResetsBloqueo", 2)

; --- Prueba del penalti ---
tolPenalti         := CfgNum("penalti", "tolPenalti", 60)          ; deteccion en la mini-region cacheada
tolPenaltiEscaneo  := CfgNum("penalti", "tolPenaltiEscaneo", 60)   ; escaneo completo (ver nota abajo)
esperaPenalti      := CfgNum("penalti", "esperaPenalti", 1500)     ; ms entre pateos (animacion)
maxIntentosPenalti := CfgNum("penalti", "maxIntentosPenalti", 40)  ; tope de pateos por prueba

; --- Prueba "QUE SELECCION ES" (elegir bandera) ---
tolBandera         := CfgNum("banderas", "tolBandera", 60)   ; ImageSearch de la bandera entre los slots
tolNombre          := CfgNum("banderas", "tolNombre", 30)    ; ImageSearch de la linea "Toca la bandera de X"
esperaBandera      := CfgNum("banderas", "esperaBandera", 1200)
maxIntentosBandera := CfgNum("banderas", "maxIntentosBandera", 30)
maxAprendidas      := CfgNum("banderas", "maxAprendidas", 0) ; 0 = sin tope
; APRENDIZAJE: la primera vez que sale un pais se resuelve por recorrido
; secuencial; al acertar se guarda el par (imagen de la linea del reto <->
; imagen de la bandera correcta) en images\aprendidas. Despues ese pais se
; reconoce por ImageSearch y se clickea su bandera directo. Un par que falle
; dos veces se borra solo y se vuelve a aprender.

; --- Reinicio de sesion para limpiar el bloqueo del sitio ---
; Metodo: ventana InPrivate nueva (sin cookies). Edge mantiene su base de
; cookies bloqueada mientras corre, asi que en vez de borrar del disco se
; abre una sesion privada limpia. Si tras 'maxResetsBloqueo' reinicios la
; etiqueta SIGUE congelada = BLOQUEO POR IP: se avisa y se detiene.
resetActivo      := CfgBool("sesion", "resetActivo", true)
urlJuego         := Cfg("sesion", "urlJuego", "https://mucho.click/")
esperaCargaReset := CfgNum("sesion", "esperaCargaReset", 3500)

; La URL sale de un fichero editable: validala o abririamos una sesion
; InPrivate en cualquier sitio que alguien ponga ahi.
if (!InStr(urlJuego, "mucho.click"))
    urlJuego := "https://mucho.click/"

; --- Interfaz ---
; panelInvisibleParaCaptura: excluye el panel de log de las capturas de
; pantalla (SetWindowDisplayAffinity). OJO: tambien lo borra del video de la
; demo, porque tools\grabar_demo.ahk captura del DC de escritorio. Ponlo en
; false antes de grabar.
panelInvisibleParaCaptura := CfgBool("interfaz", "panelInvisibleParaCaptura", false)
nivelLog := Cfg("interfaz", "nivelLog", "info")   ; "info" o "debug" (debug = todo al panel)
; ============================================================

; --- Modo seco: detecta, decide y registra sin emitir ni un clic ---
dryRun := false
For i, a in A_Args {
    if (a = "--dry-run" || a = "-n")
        dryRun := true
}

; --- Escritorio VIRTUAL (no solo el monitor primario) ---
; A_ScreenWidth/Height son el primario. Con Edge maximizado en un segundo
; monitor a la derecha, acotar con ellos daba regiones de ancho 0 y todas las
; busquedas fallaban en silencio.
SysGet, vsX, 76   ; SM_XVIRTUALSCREEN
SysGet, vsY, 77   ; SM_YVIRTUALSCREEN
SysGet, vsW, 78   ; SM_CXVIRTUALSCREEN
SysGet, vsH, 79   ; SM_CYVIRTUALSCREEN

pausado    := false   ; F9 alterna pausa/continuar
modoManual := false   ; true si la posicion la marco el usuario con F8
modoImagen := false   ; true si el boton se localizo por ImageSearch
reubicarYa := false   ; F10 pide un re-escaneo inmediato
btnSello    := ""     ; geometria de la ventana cuando se localizo el boton
avisoTapado := false  ; para no repetir el aviso de "tapado pero sigue valido"
marcaF8X   := ""      ; primera esquina del marcado manual (F8 x2)
marcaF8Y   := ""
marcaF8T   := 0       ; A_TickCount de esa primera esquina (caduca a los 20 s)

posFile          := A_ScriptDir . "\ultima_pos.ini"
penaltiImg       := A_ScriptDir . "\images\penalti.png"
pruebaBanderaImg := A_ScriptDir . "\images\prueba_bandera.png"
logFile    := A_ScriptDir . "\click_suiza.log"
logPrev    := A_ScriptDir . "\click_suiza.prev.log"
logBuffer  := ""
logHandle  := ""
logLineas  := 0
lastTick   := 0
tInicio    := A_TickCount

; Rotar el log en vez de borrarlo: la ejecucion anterior es justo la
; evidencia que hace falta cuando algo va mal.
FileDelete, %logPrev%
FileMove, %logFile%, %logPrev%, 1
logHandle := FileOpen(logFile, "w", "UTF-8")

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
logH := 260
logX := 10
logY := A_ScreenHeight - logH - 130   ; sobre la barra de tareas, con margen (para el video demo)
Gui, LogMsg:New, +HwndhLogWin +ToolWindow +AlwaysOnTop -Caption +E0x08000020
Gui, LogMsg:Color, FFFFE0
Gui, LogMsg:Font, s9, Consolas
Gui, LogMsg:Add, Edit, vStatusText ReadOnly Multi Left w540 h240, Iniciando...
WinSet, Transparent, 235, ahk_id %hLogWin%
Gui, LogMsg:Show, x%logX% y%logY% w%logW% h%logH% NoActivate

; Limpieza garantizada en las tres salidas (ESC, fin de bucle, bloqueo)
OnExit("Salir")

Log("Mundial de Clicks auto-clicker (MIT) | reto publico y consentido de midudev | sin DoS ni CAPTCHAs de terceros")
Log("=== click_suiza iniciado | pantalla " . A_ScreenWidth . "x" . A_ScreenHeight . " | escritorio virtual " . vsW . "x" . vsH . " ===")
Log("Config: auto-ajuste " . (autoAjuste ? "ON" : "OFF") . ", ventana " . ventanaEvalMs . " ms, objetivo " . paisObjetivo . ", jitter +/-" . jitterPct . "%" . (FileExist(cfgFile) ? " (config.ini)" : " (defectos)"))
if (dryRun) {
    Log("*** MODO SECO (--dry-run): no se emitira ningun clic ***")
    ; Sin clicks NO hay actividad que medir: la etiqueta "+1 xN" no se anima
    ; nunca, el recorte del detector sale IGUAL en todos los chequeos y el
    ; bot acaba declarando bloqueo y CERRANDO Y ABRIENDO ventanas de Edge del
    ; usuario. Un modo que promete no tocar nada no puede hacer eso, asi que
    ; se apaga la gestion de sesion entera: lectura de la URL (que usa el
    ; portapapeles), apertura de la InPrivate y reinicios por congelamiento.
    if (resetActivo) {
        resetActivo := false
        Log("Modo seco: gestion de sesion DESACTIVADA (sin clicks no hay actividad que medir, asi que el detector de congelamiento reiniciaria sesiones sin motivo)")
    }
}

; --- GDI+ (captura de zonas a PNG, recortes de deteccion, medicion) ---
gdipToken := IniciarGdiPlus()
if (!gdipToken)
    Log("AVISO: no pude iniciar GDI+; el aprendizaje de banderas y los recortes fallaran")

Fase("Iniciando...")   ; rotulo de fase para el video (ver tools\grabar_demo.ahk)

; --- Las plantillas dependen de la resolucion y la escala ---
; Sin esta comprobacion, quien clona el repo con otra pantalla solo ve
; "No se encontro el boton", que suena a problema de la pagina.
ComprobarEntornoPlantillas()

; --- Preparar recortes de deteccion ---
refBtn := PrepararRecorte(imgBoton)
if (!refBtn.ok) {
    Log("ERROR: no pude preparar el recorte de deteccion del boton")
    MsgBox, 4144, Error, No se pudo generar el recorte de deteccion del boton.`nRevisa images\suiza_btn.png
    ExitApp
}

penaltiRef := ""
if (FileExist(penaltiImg)) {
    pr := PrepararRecorte(penaltiImg)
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
    qr := PrepararRecorte(pruebaBanderaImg)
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
; Carga TOLERANTE A HUECOS: un par borrado (por fallar dos veces SEGUIDAS) no debe
; cortar la carga del resto. 'Loop, Files' enumera alfabeticamente, asi que
; nombre_10 llega antes que nombre_2: por eso cada par guarda su propio idx.
dirApre := A_ScriptDir . "\images\aprendidas"
if (!FileExist(dirApre))
    FileCreateDir, %dirApre%
aprendidas := []
Loop, Files, %dirApre%\nombre_*.png
{
    SplitPath, A_LoopFileName, , , , baseNom
    idx := SubStr(baseNom, 8)          ; "nombre_" son 7 caracteres
    if (idx = "" || idx + 0 <= 0)
        continue
    ff := dirApre . "\bandera_" . idx . ".png"
    if (!FileExist(ff))
        continue
    fw := 0
    fh := 0
    TamanoImagen(ff, fw, fh)
    if (fw < 1)
        continue
    aprendidas.Push({nom: A_LoopFileFullPath, flag: ff, fw: fw, fh: fh, fallos: 0, idx: idx + 0})
}
Log("Banderas aprendidas: " . aprendidas.Length() . (maxAprendidas > 0 ? "/" . maxAprendidas : ""))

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

ActivarEdge(edgeHwnd)

; --- Manejo de sesion: URL del juego ---
gameURL := ""
esInPrivate := false
ventanaOriginal := 0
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
}

; --- Asegurar que trabajamos en una ventana InPrivate ---
; La ventana encontrada puede ser un tab NORMAL del usuario. Detectamos
; por el titulo ("[InPrivate]" / "InPrivado"). Si NO es InPrivate, abrimos
; una sesion InPrivate limpia y pasamos a trabajar sobre ella. La ventana
; normal original se mantiene intacta (ResetSesion no la cierra).
if (resetActivo) {
    esInPrivate := (InStr(tituloEncontrado, "InPrivate") || InStr(tituloEncontrado, "InPrivad"))
    esJuego     := (InStr(tituloEncontrado, "Mundial") || InStr(tituloEncontrado, "mucho") || InStr(tituloEncontrado, "Clicks"))
    ; ventanaOriginal se fija AQUI, ya sabiendo si la ventana encontrada era
    ; una InPrivate: si lo era, no es "la ventana normal del usuario" y
    ; excluirla en los reinicios era pasar el mismo hwnd (ya cerrado) dos
    ; veces, dejando la ventana normal del usuario sin excluir. 0 = sin
    ; exclusion (ningun hwnd vale 0).
    ; Solo se renuncia a proteger la ventana encontrada si es una InPrivate
    ; QUE ADEMAS esta en el juego: esa es la que pudo abrir una ejecucion
    ; anterior de este mismo bot. Una InPrivate del usuario con SUS pestanas
    ; (correo, banco) tambien lleva la marca "[InPrivate]" en el titulo, y
    ; darla por nuestra era el permiso para cerrarsela en un reinicio.
    ventanaOriginal := (esInPrivate && esJuego) ? 0 : edgeHwnd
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
} else {
    ventanaOriginal := 0
}

; --- Panel de log fuera del alcance de ImageSearch (opcional) ---
if (panelInvisibleParaCaptura) {
    if (OcultarPanelDeCaptura(hLogWin)) {
        Log("Panel excluido de las capturas (visible para ti, invisible para ImageSearch)")
    } else {
        ; Plan B obligatorio: SetWindowDisplayAffinity exige Windows 10 2004+
        RectEdge(edgeHwnd, pex1, pey1, pex2, pey2)
        Gui, LogMsg:Show, NoActivate x%pex2% y%pey1%
        Log("AVISO: no pude excluir el panel de la captura; lo he movido fuera de Edge")
    }
}

; ============================================================
;  LOCALIZAR EL BOTON (cache -> escaneo -> hay reto? -> reintento)
; ============================================================
IniRead, uX, %posFile%, boton, x
IniRead, uY, %posFile%, boton, y
IniRead, uRuta, %posFile%, boton, ruta
cacheValida := (uX != "ERROR" && uRuta = imgBoton)
Log("Cache ultima_pos.ini: " . (cacheValida ? "x=" . uX . " y=" . uY : "no valida"))

res := {ok: false}
Loop, 3 {
    if (cacheValida)
        res := BuscarRapido(refBtn, tolBoton, uX, uY)
    if (!res.ok)
        res := BuscarBoton(refBtn, tolBoton, edgeHwnd)
    if (res.ok)
        break
    ; el boton no aparece: habra algun reto en pantalla?
    if (!ManejarPenalti(edgeHwnd) && !ManejarPruebaBandera(edgeHwnd))
        break
}

; El Loop de arriba NO es instantaneo (ManejarPenalti puede tardar hasta
; maxIntentosPenalti x esperaPenalti = ~60 s), asi que el hilo de $F8 puede
; haber terminado ya un marcado completo. Borrar btnX/btnY/btnAncho/btnAlto a
; ciegas se cargaba esa marca dejando modoManual en true: el bot acababa
; clicando alrededor de 0,0 (la esquina del boton Inicio) y, por estar en
; manual, conservando esa posicion para siempre.
if (!modoManual) {
    btnX := 0
    btnY := 0
    btnAncho := 0
    btnAlto  := 0
}
if (res.ok) {
    ; La deteccion por imagen gano: una marca hecha ANTES de que terminara
    ; no vale, y dejar modoManual en true a la vez que modoImagen deshabilita
    ; la relocalizacion por imagen tras cada reinicio de sesion.
    modoManual := false
    modoImagen := true
    btnX := res.x
    btnY := res.y
    btnAncho := refBtn.w
    btnAlto  := refBtn.h
    GuardarPos(posFile, btnX, btnY, imgBoton)
    Log("Boton " . paisObjetivo . " en " . btnX . "," . btnY)
} else if (modoManual) {
    ; El hilo de $F8 completo un marcado mientras corria el Loop de arriba:
    ; la marca del usuario ya es valida y el bucle de espera de abajo
    ; rompe en la primera vuelta, asi que pedirsela otra vez solo genera
    ; cuatro lineas de log que contradicen lo que acaba de pasar.
    Log("Boton no encontrado por imagen, pero ya lo marcaste con F8: uso " . btnX . "," . btnY . " (" . btnAncho . "x" . btnAlto . ")")
} else {
    ; MODO MANUAL. Sin MsgBox bloqueante: cuenta atras en el panel. El bot
    ; no puede quedarse esperando indefinidamente a un dialogo que nadie va
    ; a cerrar si la maquina esta desatendida.
    Log("Boton no encontrado - MODO MANUAL")
    Log("Marca el boton de " . paisObjetivo . " con DOS pulsaciones de F8 (con Edge activo):")
    Log("  1) puntero en la esquina superior-izquierda -> F8")
    Log("  2) puntero en la esquina inferior-derecha   -> F8")
    Log("Para el modo automatico, recaptura con capturar_suiza.ahk")
    esperaF8 := 30
    Loop, %esperaF8% {
        if (modoManual)
            break
        PanelEstado("ESPERANDO MARCADO MANUAL (F8 x2)"
            . "`n1) esquina superior-izquierda -> F8"
            . "`n2) esquina inferior-derecha   -> F8"
            . "`nQuedan " . (esperaF8 - A_Index + 1) . " s. Edge debe estar activo.")
        Sleep, 1000
    }
    if (!modoManual) {
        Log("ERROR: nadie marco la posicion con F8 en " . esperaF8 . " s.")
        Log("Que hacer: 1) abre mucho.click en Edge MAXIMIZADO  2) ejecuta capturar_suiza.ahk")
        Log("            opcion 1 y recaptura images\suiza_btn.png  3) vuelve a ejecutar este script.")
        Log("Las plantillas del repo se capturaron en 3840x2160 al 150%: en otra pantalla NO casan.")
        TrayTip, Mundial de Clicks, No se encontro el boton y nadie marco con F8. Mira click_suiza.log., 10, 2
        ExitApp
    }
}

; Un marcado valido SIEMPRE trae dos esquinas separadas; 0x0 es marca rota
; (o pisada). No se valida la zona derivada porque CalcularZona nunca da un
; lado menor de 17 px: la rama del else fabrica 16x16 incluso desde 0,0,0,0,
; asi que comprobarla ahi no cazaria nunca este caso.
if (modoManual && (btnAncho < 1 || btnAlto < 1)) {
    Log("ERROR: el marcado manual no tiene tamano (" . btnAncho . "x" . btnAlto . "); no clickeo a ciegas")
    Log("Vuelve a marcar con DOS pulsaciones de F8 en esquinas distintas.")
    ExitApp
}

; --- Zona de click aleatoria (humanizado) ---
; En modo manual la zona ya la calculo $F8 con las esquinas marcadas:
; recalcularla aqui la pisaria con lo que hubiera quedado en btnAncho/btnAlto.
if (!modoManual) {
    zx1 := 0
    zy1 := 0
    zx2 := 0
    zy2 := 0
    CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
}

; ============================================================
;  LOOP PRINCIPAL (rafagas + auto-ajuste por ACTIVIDAD del contador)
; ============================================================
Log("CLICKEANDO (listo en " . (A_TickCount - tInicio) . " ms) - ESC detiene, F9 pausa, F12 estadisticas")

totalClicksOK := 0
tipX := logX
tipY := logY - 60
botonUbicado := true

; --- Estrategias de RAFAGA y estado del bandit epsilon-greedy ---
estrategias := []
estrategias.Push({nombre: "corta 1-4",   bMin: 1,  bMax: 4,  pausa: 130})
estrategias.Push({nombre: "media 20-30", bMin: 20, bMax: 30, pausa: 230})
estrategias.Push({nombre: "larga 50-70", bMin: 50, bMax: 70, pausa: 380})
estN := estrategias.Length()
estScore := []   ; media movil con descuento de la puntuacion de cada estrategia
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
cambios   := 0     ; muestras en que la zona del contador cambio (animacion)
muestras  := 0     ; muestras tomadas de esa zona
hashPrev  := -1
tHash     := 0     ; ultimo muestreo (el muestreo va por TIEMPO, no por click)
tTip      := 0     ; ultimo repintado del panel
quietas   := 0     ; muestras seguidas SIN cambio (dispara el escaneo completo)
iterSinEscaneo := 0 ; vueltas sin escaneo completo (red de seguridad)
ventanasTotales := 0
primeraIter := true
avisoReto := false   ; para no repetir el aviso del reto de Cloudflare
resetsBloqueo := 0   ; reinicios por bloqueo acumulados
ventanasBuenas := 0  ; chequeos con CAMBIO seguidos (para limpiar resetsBloqueo)
congeladosSeguidos := 0   ; chequeos IGUAL seguidos (se exige persistencia)
chequeosInvalidos := 0    ; chequeos que no se pudieron ejecutar (ErrorLevel 2)
fallosReubic := 0    ; fallos seguidos al reubicar el boton tras un reto
esperasSinBoton := 0 ; vueltas seguidas esperando sin boton (para el aviso)
clicksCheck := 0     ; clicks acumulados para el chequeo de congelamiento
cropPrevFile := A_Temp . "\click_suiza_bloqueo.png"  ; recorte del periodo anterior
cropPrevListo := false
cpX := 0    ; coordenadas con las que se SELLO ese recorte: compararlo en otra
cpY := 0    ; region da un "cambio" falso que enmascara el bloqueo real
cpW := 0
cpH := 0
lblX1 := 0
lblY1 := 0
lblX2 := 0
lblY2 := 0

While (maxClicksTotal = 0 || totalClicksOK < maxClicksTotal) {
    EsperarSiPausado()

    ; La ventana de Edge puede haber muerto (reinicio fallido, cierre manual).
    ; Sin esto, edgeHwnd apuntaria a una ventana inexistente y TODAS las
    ; busquedas fallarian en silencio para siempre.
    if (!AsegurarVentanaEdge()) {
        Sleep, 1500
        continue
    }
    ActivarEdge(edgeHwnd)

    ; --- 1) RETOS primero (penal / bandera): tambien congelan el conteo ---
    ; El escaneo completo costo ~450 ms (penalti) + ~160 ms (quiz) en la
    ; sesion medida (con el anclaje anterior; sin re-medir desde entonces)
    ; y acerto 0 de 262 veces: los 6 retos los cazo el chequeo
    ; rapido cacheado, en 0 ms. Solo se escanea a fondo si el contador lleva
    ; rato quieto, si no hay auto-ajuste (no hay senal de quietud), o cada
    ; 40 vueltas como red de seguridad.
    huboPrueba := 0
    if (!primeraIter) {
        ; La peticion de F10 se CONSUME aqui, en el mismo punto donde se lee.
        ; Borrarla al final del bloque la tiraba sin efecto: entre medias
        ; corren ManejarPenalti y ManejarPruebaBandera, que en el peor caso
        ; tardan mas de un minuto, y el hilo del hotkey interrumpe al
        ; principal. Ademas asi un F10 pulsado en la primera vuelta (con el
        ; bloque saltado por primeraIter) sobrevive hasta la siguiente.
        pedirEscaneo := reubicarYa
        reubicarYa := false
        escanear := (!autoAjuste) || (quietas >= 6) || (iterSinEscaneo >= 40) || pedirEscaneo
        iterSinEscaneo := escanear ? 0 : iterSinEscaneo + 1
        huboPrueba := ManejarPenalti(edgeHwnd, escanear)
        if (huboPrueba = 0)
            huboPrueba := ManejarPruebaBandera(edgeHwnd, escanear)
        if (huboPrueba && modoImagen) {
            r2 := BuscarRapido(refBtn, tolBoton, btnX, btnY)
            if (!r2.ok)
                r2 := BuscarBoton(refBtn, tolBoton, edgeHwnd)
            ; Se calcula ANTES del if y en su propia sentencia. Meterlo dentro
            ; de la condicion con el operador coma -- (s := Sello(), s != "" &&
            ; s = btnSello) -- NO funciona en AHK v1: comprobado ejecutandolo,
            ; la expresion se evalua como "el sello no esta vacio" y daba por
            ; buena la posicion aunque la ventana hubiera cambiado de tamano,
            ; que es justo lo contrario de lo que esta guarda tiene que hacer.
            selloAhora := SelloVentanaEdge()
            if (r2.ok) {
                btnX := r2.x
                btnY := r2.y
                CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
                GuardarPos(posFile, btnX, btnY, imgBoton)
                cropPrevListo := false   ; el baseline se sello con las coordenadas viejas
                hashPrev := -1           ; el hash anterior es de antes del reto
                fallosReubic := 0
                Log("Boton reubicado en " . btnX . "," . btnY)
            } else if (huboPrueba = 1 && selloAhora != "" && selloAhora = btnSello) {
                ; NO ES CLICKEAR A CIEGAS: la ventana de Edge esta EXACTAMENTE
                ; igual (misma posicion y mismo tamano) que cuando se localizo
                ; el boton, asi que el boton sigue donde estaba. Que ImageSearch
                ; no lo reconozca ahora no significa que se haya movido, y en
                ; este juego el caso normal es que este TAPADO POR SUS PROPIAS
                ; etiquetas "+1 xN": cuantos mas votos acumula la celda, mas
                ; ilegible se vuelve para la plantilla. Dejar de clickear ahi
                ; seria rendirse justo por haber funcionado bien.
                ; El boton solo puede moverse si cambia la maquetacion, y la
                ; maquetacion de este sitio es responsive AL TAMANO DE VENTANA:
                ; por eso el sello de la ventana es la condicion correcta, y no
                ; el reconocimiento de la imagen.
                ;
                ; Se exige ademas 'huboPrueba = 1' (reto RESUELTO). Con un 2
                ; -reto presente que agoto el tope de intentos- la carta sigue
                ; en pantalla tapando el boton de verdad, y clickear ahi seria
                ; pulsar la carta, no el boton. Ese caso si cae abajo y para.
                fallosReubic := 0
                if (!avisoTapado) {
                    avisoTapado := true
                    Log("No reconozco el boton, pero la ventana no se ha movido: sigo clickeando en " . btnX . "," . btnY)
                }
            } else {
                ; Aqui SI hay motivo para parar: o la ventana cambio de tamano
                ; o de sitio (la maquetacion pudo recolocar el boton), o no se
                ; pudo leer su geometria. Se toleran dos vueltas porque el
                ; fallo suele ser transitorio (la carta del reto aun se cierra).
                fallosReubic++
                if (fallosReubic >= 2) {
                    botonUbicado := false
                    cropPrevListo := false
                    fallosReubic := 0
                    Log("La ventana de Edge cambio y no reubico el boton: NO clickeo a ciegas")
                    continue
                }
            }
        }
    }
    primeraIter := false

    ; --- 2) Si el boton no esta ubicado, ubicarlo ahora; nunca a ciegas ---
    ; Sin guardar por 'resetActivo': la proteccion contra clickear a ciegas
    ; tiene que valer TAMBIEN cuando el usuario desactiva la gestion de sesion.
    if (!botonUbicado) {
        if (modoManual) {
            ; En modo manual la imagen no casa por diseno: no hay nada que
            ; reubicar. Se conserva la posicion marcada; F8 la vuelve a marcar.
            botonUbicado := true
            Log("Modo manual: conservo " . btnX . "," . btnY . " (F8 para re-marcar)")
        } else {
            rb := BuscarBoton(refBtn, tolBoton, edgeHwnd)
            if (!rb.ok && (ManejarPenalti(edgeHwnd, true) = 1 || ManejarPruebaBandera(edgeHwnd, true) = 1))
                rb := BuscarBoton(refBtn, tolBoton, edgeHwnd)
            if (rb.ok) {
                btnX := rb.x
                btnY := rb.y
                CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
                GuardarPos(posFile, btnX, btnY, imgBoton)
                botonUbicado := true
                cropPrevListo := false
                hashPrev := -1
                avisoReto := false
                if (esperasSinBoton > 0)
                    Log("Boton recuperado tras " . Round(esperasSinBoton * 1.5) . " s sin clickear")
                esperasSinBoton := 0
                ToolTip
                Log("Boton reubicado en " . btnX . "," . btnY)
            } else if (RetoHumano(edgeHwnd)) {
                ; Verificacion de Cloudflare ("No soy un robot"): NO la resuelve
                ; el bot; se pausa y le pide al usuario que de ese unico clic.
                ; Continua solo en cuanto vuelve a detectar el boton.
                Fase("Verificacion de Cloudflare (hazla tu)")
                PanelEstado("*** VERIFICACION DE CLOUDFLARE ***`nCompleta el checkbox 'No soy un robot' en el navegador.`nEl bot continua solo al detectar el boton.")
                if (!avisoReto) {
                    Log("Reto de Cloudflare detectado: completa la verificacion manualmente (el bot sigue solo)")
                    TrayTip, Mundial de Clicks, Verificacion de Cloudflare: hazla tu. El bot continua solo., 10, 1
                    avisoReto := true
                }
                Sleep, 1500
                continue
            } else {
                ; ATASCO. El bot esta parado sin clickear y no sabe por que:
                ; no encuentra el boton y tampoco hay un reto de Cloudflare
                ; que lo explique. Tiene que VERSE. Con este mensaje en
                ; "debug" (que es lo que hacia antes) el panel y el rotulo de
                ; fase seguian diciendo "Votando por Suiza" mientras el bot
                ; llevaba minutos sin hacer nada, que es la peor forma de
                ; fallar: en silencio y aparentando normalidad.
                esperasSinBoton++
                Fase("Sin boton - esperando")
                PanelEstado("*** NO ENCUENTRO EL BOTON ***"
                    . "`nLlevo " . Round(esperasSinBoton * 1.5) . " s esperando sin clickear."
                    . "`nF8 (x2) lo marca a mano | F10 fuerza re-escaneo"
                    . "`nSi acabas de cambiar de pantalla, recaptura con capturar_suiza.ahk.")
                ; Al log: la primera vez y luego cada ~30 s, para no inundarlo
                ; (el bucle da una vuelta cada 1,5 s).
                if (esperasSinBoton = 1 || Mod(esperasSinBoton, 20) = 0)
                    Log("Boton aun no ubicado; espero sin clickear (" . Round(esperasSinBoton * 1.5) . " s)")
                Sleep, 1500
                continue
            }
        }
    }

    ; --- zona del contador "+1 xN" (se recalcula por si el boton se reubico) ---
    zcW := (btnAncho < 10) ? 200 : btnAncho
    zcH := (btnAlto  < 10) ?  60 : btnAlto
    CalcularZonaContador(btnX, btnY, zcW, zcH, lblX1, lblY1, lblX2, lblY2)
    lblW := lblX2 - lblX1
    lblH := lblY2 - lblY1

    ; --- 3) Una RAFAGA segun la estrategia actual (posicion e intervalo aleatorios) ---
    Fase("Votando por " . paisObjetivo)
    est := estrategias[estActual]
    Random, rafaga, % est.bMin, % est.bMax
    intraMin := Round(intraClick * (100 - jitterPct) / 100)
    intraMax := Round(intraClick * (100 + jitterPct) / 100)
    MouseGetPos, ratonX, ratonY   ; para devolverle el raton al usuario tras la rafaga
    Loop, %rafaga% {
        EsperarSiPausado()
        Random, rx, %zx1%, %zx2%
        Random, ry, %zy1%, %zy2%
        Clic(rx, ry)
        totalClicksOK++
        clicksVentana++
        MuestrearActividad(lblX1, lblY1, lblW, lblH)
        Random, dRnd, %intraMin%, %intraMax%
        Sleep, %dRnd%
    }
    ; Si el usuario tenia el raton FUERA del boton, devuelveselo: entre rafagas
    ; hay 130-380 ms de pausa y al menos recupera el puntero. (El foco sigue
    ; siendo de Edge: eso no tiene arreglo sin dejar de funcionar.)
    if (ratonX < zx1 || ratonX > zx2 || ratonY < zy1 || ratonY > zy2)
        MouseMove, %ratonX%, %ratonY%, 0

    ; Panel una vez por rafaga, no una vez por click (el ToolTip por click
    ; costaba 1,88 ms x 25 clicks = ~47 ms de cada rafaga media).
    if (A_TickCount - tTip >= 250) {
        tTip := A_TickCount
        segTot := (A_TickCount - tInicio) / 1000.0
        ; En modo seco NO se emite ni un clic, pero 'totalClicksOK' sigue
        ; contando los que se habrian hecho. Decir "Clicks: 72" a secas se lee
        ; como que esta votando, y el usuario se queda esperando a ver
        ; etiquetas "+1" que no van a aparecer nunca. Aqui se dice sin rodeos.
        PanelEstado(paisObjetivo . " | " . est.nombre
            . (dryRun ? "`n*** MODO SECO: NO se esta clickeando (quita --dry-run para votar) ***" : "")
            . "`nClicks" . (dryRun ? " SIMULADOS: " : ": ") . totalClicksOK
            . "  (" . Round(totalClicksOK / (segTot < 1 ? 1 : segTot), 2) . "/s)"
            . "  ventana: " . clicksVentana
            . "`nBanderas: " . aprendidas.Length() . "   resets: " . resetsBloqueo . "/" . maxResetsBloqueo
            . "`nESC salir | F9 pausa | F8 marcar | F10 re-escanear | F11 auto | F12 stats")
    }

    ; --- Chequeo de bloqueo por CONGELAMIENTO cada 'clicksPorCheck' clicks ---
    clicksCheck += rafaga
    ; '!dryRun' es redundante con el apagado de resetActivo del arranque, pero
    ; se deja explicito en el punto peligroso: este bloque es el UNICO que
    ; cierra ventanas del usuario, y en modo seco su veredicto (siempre IGUAL)
    ; es basura por construccion.
    if (resetActivo && !dryRun && clicksCheck >= clicksPorCheck) {
        clicksCheck := 0
        congelado := false
        ; elCrop guarda el resultado del chequeo de ESTE periodo y hay que
        ; reiniciarlo a mano: es de ambito de script, asi que si no se llega a
        ; comparar (no habia baseline) conservaria el valor del periodo
        ; anterior y se leeria como si SI se hubiera medido.
        ;   -1 = no se llego a comparar | 0 = IGUAL | 1 = cambio | 2 = fallo
        elCrop := -1
        if (cropPrevListo) {
            ; Comparar EXACTAMENTE donde se sello el recorte, no donde este
            ; ahora la etiqueta: si el boton se reubico, buscar la aguja del
            ; periodo anterior en la region nueva da "cambio" siempre.
            sbx1 := (cpX - 4 > vsX) ? cpX - 4 : vsX
            sby1 := (cpY - 4 > vsY) ? cpY - 4 : vsY
            sbx2 := cpX + cpW + 4
            sby2 := cpY + cpH + 4
            ImageSearch, cbx, cby, %sbx1%, %sby1%, %sbx2%, %sby2%, *%tolCrop% %cropPrevFile%
            elCrop := ErrorLevel
            if (elCrop = 2) {
                ; La busqueda no se pudo ejecutar. Meterlo en el mismo saco que
                ; "cambio" dejaria el bot reportando "activo" para siempre.
                chequeosInvalidos++
                cropPrevListo := false
                Log("AVISO: el chequeo de bloqueo no se pudo ejecutar (ErrorLevel 2) x" . chequeosInvalidos)
            } else {
                chequeosInvalidos := 0
                congelado := (elCrop = 0)
                congeladosSeguidos := congelado ? congeladosSeguidos + 1 : 0
                ; Se exige PERSISTENCIA: el recorte es mayoritariamente fondo
                ; estatico (incluye el propio boton), asi que un unico "IGUAL"
                ; no basta para cerrar Edge y declarar bloqueo.
                if (congelado && congeladosSeguidos < 2)
                    congelado := false
                Log("Check congelamiento: " . (elCrop = 0 ? "IGUAL (" . congeladosSeguidos . "/2)" : "cambio (activo)")
                  , (elCrop = 0) ? "info" : "debug")
            }
        }

        ; Un reto en pantalla tambien congela el contador. Solo un reto
        ; RESUELTO (codigo 1) explica el congelamiento; un reto que agoto el
        ; tope (codigo 2) no lo explica: se trata como bloqueo.
        pe := 0
        ba := 0
        if (congelado) {
            pe := ManejarPenalti(edgeHwnd, true)
            if (pe = 0)
                ba := ManejarPruebaBandera(edgeHwnd, true)
        }
        if (congelado && (pe = 1 || ba = 1)) {
            Log("Congelado por un RETO; resuelto")
            ventanasBuenas := 0
            congeladosSeguidos := 0
            if (modoImagen) {
                r3 := BuscarBoton(refBtn, tolBoton, edgeHwnd)
                if (r3.ok) {
                    btnX := r3.x
                    btnY := r3.y
                    CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
                }
            }
            cropPrevListo := false
            hashPrev := -1
        } else if (congelado) {
            ventanasBuenas := 0
            if (pe = 2 || ba = 2)
                Log("Reto detectado pero NO superado tras agotar el tope: lo trato como bloqueo")
            if (resetsBloqueo >= maxResetsBloqueo) {
                ; Sin MsgBox: no pide ninguna decision (la instruccion siguiente
                ; es ExitApp de todos modos) y dejaria la maquina con un dialogo
                ; abierto en vez de terminar limpiamente.
                Log("BLOQUEO POR IP: reinicie " . resetsBloqueo . " vez(ces) y la etiqueta sigue congelada.")
                Log("Abrir una sesion InPrivate nueva NO lo resolvio, asi que no es un bloqueo por cookies.")
                Log("El bloqueo por IP es temporal (~1 h). Cambiar la IP queda fuera del alcance de esta version.")
                Fase("BLOQUEO POR IP - deteniendo")
                ToolTip
                TrayTip, Mundial de Clicks, Bloqueo por IP: el sitio dejo de contar. Bot detenido., 10, 2
                SoundBeep, 700, 250
                Log("Detenido por BLOQUEO POR IP (clicks " . totalClicksOK . ")")
                ExitApp
            }
            resetsBloqueo++
            congeladosSeguidos := 0
            Log("Etiqueta congelada -> sesion nueva (reinicio " . resetsBloqueo . "/" . maxResetsBloqueo . ")")
            ReiniciarSesionCompleta()
            cropPrevListo := false
            hashPrev := -1
            continue
        } else if (elCrop = 1) {
            ; CAMBIO REAL medido -> la sesion esta viva; 2 seguidos limpian el
            ; contador de reinicios (por si el bloqueo era de cookies y el
            ; reinicio si lo resolvio).
            ;
            ; Solo el 1 acredita actividad. Los otros tres casos NO son prueba
            ; de que el sitio siga contando, y darlos por buenos hacia que
            ; 'resetsBloqueo' oscilase 0 -> 1 -> 0 sin alcanzar nunca el tope,
            ; dejando el corte por BLOQUEO POR IP inalcanzable y al bot
            ; cerrando y reabriendo la ventana InPrivate del usuario para
            ; siempre sobre una IP ya bloqueada:
            ;   -1 no hubo baseline (es justo el estado tras cada reinicio)
            ;    0 IGUAL, aunque sea el primero de los dos que se exigen
            ;    2 la busqueda no se pudo ejecutar
            ventanasBuenas++
            if (ventanasBuenas >= 2)
                resetsBloqueo := 0
        }

        ; Sellar el recorte actual como baseline del proximo periodo, guardando
        ; las coordenadas con las que se tomo.
        CalcularZonaContador(btnX, btnY, zcW, zcH, lblX1, lblY1, lblX2, lblY2)
        lblW := lblX2 - lblX1
        lblH := lblY2 - lblY1
        if (GuardarZonaPNG(lblX1, lblY1, lblW, lblH, cropPrevFile)) {
            cropPrevListo := true
            cpX := lblX1
            cpY := lblY1
            cpW := lblW
            cpH := lblH
        } else {
            cropPrevListo := false
        }
    }

    ; --- pausa entre rafagas (con jitter); se sigue muestreando la actividad ---
    pausaMin := Round(est.pausa * (100 - jitterPct) / 100)
    pausaMax := Round(est.pausa * (100 + jitterPct) / 100)
    Random, pz, %pausaMin%, %pausaMax%
    tP := A_TickCount
    while (A_TickCount - tP < pz) {
        Sleep, 40
        MuestrearActividad(lblX1, lblY1, lblW, lblH)
    }

    ; --- 4) Fin de ventana -> medir y auto-ajustar la estrategia ---
    if (autoAjuste && (A_TickCount - tVentana) >= ventanaEvalMs) {
        dt := (A_TickCount - tVentana) / 1000.0
        if (dt < 0.5)
            dt := 0.5
        ; Puntuacion INVARIANTE a la densidad de muestreo: clicks por segundo
        ; multiplicados por la fraccion de tiempo en que la etiqueta se estuvo
        ; animando. Es un indice RELATIVO para comparar estrategias entre si,
        ; no "clicks/s que el sitio registra": eso no es medible desde aqui.
        tasaClicks := clicksVentana / dt
        ratio := (muestras > 0) ? (cambios / muestras) : 0
        score := tasaClicks * ratio
        estVeces[estActual] := estVeces[estActual] + 1
        ; La primera medicion de un brazo SIEMBRA su media en vez de
        ; descontarse contra el 0.0 de arranque. Con alfa 0.35 esa primera
        ; ventana valia solo el 35% de su valor real (la segunda el 58%, la
        ; tercera el 73%), asi que MejorIdx comparaba estimaciones con sesgos
        ; distintos segun cuantas veces se hubiera evaluado cada estrategia: el
        ; brazo que ganaba la primera ronda convergia a su valor real y los
        ; otros se quedaban anclados en el 35% del suyo, de modo que destronarlo
        ; con una sola exploracion exigia puntuar ~2,9 veces mas.
        if (estVeces[estActual] = 1)
            estScore[estActual] := score
        else
            estScore[estActual] := estScore[estActual] + alfaScore * (score - estScore[estActual])
        ventanasTotales++
        Log("EVAL [" . est.nombre . "]: indice " . Round(score, 2) . " (" . Round(tasaClicks, 2) . " clicks/s x ratio " . Round(ratio, 2) . ") en " . Round(dt, 1) . "s, " . clicksVentana . " clicks")

        ; epsilon decreciente: explorar mucho al principio, casi nada al final
        eps := epsilonExplor * (0.9 ** ventanasTotales)
        if (eps < 0.05)
            eps := 0.05
        estActual := ElegirEstrategia(estScore, estVeces, eps)
        mejor := MejorIdx(estScore)
        Log("Proxima estrategia: " . estrategias[estActual].nombre . " | mejor: " . estrategias[mejor].nombre . " (indice " . Round(estScore[mejor], 2) . ", epsilon " . Round(eps, 2) . ")")

        clicksVentana := 0
        tVentana  := A_TickCount
        cambios   := 0
        muestras  := 0
        hashPrev  := -1
    }
}

Log("FIN: " . totalClicksOK . " clicks. Cerrando.")
ExitApp

; ============================================================
;  HOTKEYS
;  ESC, F8 y F10-F12 solo con Edge activo: si fueran globales,
;  F12 le robaria DevTools a cualquier navegador y F10 el menu a
;  cualquier aplicacion. Ctrl+Alt+Esc queda como salida global.
;  El prefijo $ fuerza el hook de teclado: evita que un
;  `Send, {Escape}` del propio script (CapturarURL) dispare el
;  hotkey y cierre solo.
; ============================================================

; Salida deliberada desde cualquier ventana
^!Escape::
    Log("Detenido por Ctrl+Alt+Esc (clicks " . totalClicksOK . ")")
    ExitApp
return

; F9 pausa / continua. Global a proposito: es la valvula para recuperar
; el PC, y hay que poder pulsarla aunque el foco no este en Edge.
$F9::
    pausado := !pausado
    Log(pausado ? "PAUSADO (F9 para continuar)" : "Reanudado (F9)")
return

#If WinActive("ahk_exe msedge.exe")

$Escape::
    Log("Detenido por ESC (clicks " . totalClicksOK . ")")
    ExitApp
return

; Marca (o re-marca) a mano el boton, con DOS pulsaciones: esquina
; superior-izquierda y esquina inferior-derecha. Con una sola marca el
; tamano quedaba en 0 y entonces la zona de click degradaba a 17x17 px y
; la zona del contador caia a un recuadro adivinado de 200x60, que
; descuadra el auto-ajuste y la deteccion de congelamiento.
; Sobrevive a los reinicios de sesion: en modo manual la imagen no casa
; por diseno, asi que sin esto el primer reinicio colgaba el bot.
$F8::
    ; (marcaF8X/marcaF8Y/marcaF8T son globales: 'static' solo vale dentro de
    ;  una funcion, y una etiqueta de hotkey no lo es)
    ; La posicion se lee al PULSAR, antes del KeyWait, igual que en
    ; capturar_suiza.ahk: leerla despues fijaria la esquina donde este el
    ; raton al soltar, que con el tope de 2 s de abajo puede ser otro sitio.
    MouseGetPos, mmX, mmY
    ; Antirrebote: sin esperar a que se suelte la tecla, el auto-repeat del
    ; teclado (a partir de ~0,5 s manteniendola) dispara el hotkey dos veces
    ; con el puntero en el mismo sitio y las dos "esquinas" salen iguales.
    ; Con timeout a proposito: un KeyWait sin tope se colgaria para siempre si
    ; el estado logico de la tecla se queda pegado y, con
    ; #MaxThreadsPerHotkey en 1, eso mataria F8 el resto de la ejecucion.
    KeyWait, F8, T2
    ; Marcado abandonado (cambio de idea, se perdio el foco de Edge, o un F8
    ; por error durante el arranque): la esquina vieja CADUCA en vez de
    ; emparejarse con una pulsacion de minutos despues, que daria un
    ; rectangulo arbitrario capaz de abarcar media pantalla.
    if (marcaF8X != "" && A_TickCount - marcaF8T > 20000) {
        marcaF8X := ""
        marcaF8Y := ""
        Log("F8: el marcado anterior caduco; esta pulsacion es la esquina 1/2")
    }
    if (marcaF8X = "") {
        marcaF8X := mmX
        marcaF8Y := mmY
        marcaF8T := A_TickCount
        Log("F8 (1/2): esquina superior-izquierda en " . mmX . "," . mmY . ". Pulsa F8 en la inferior-derecha antes de 20 s (Shift+F8 cancela).")
        PanelEstado("MARCADO MANUAL (1/2)`nEsquina superior-izquierda fijada en " . mmX . "," . mmY . ".`nColoca el puntero en la esquina inferior-derecha y pulsa F8.`nCaduca en 20 s. Shift+F8 cancela.")
        return
    }
    ; Dos esquinas casi en el mismo punto no describen ningun boton: la zona
    ; de click degradaria a 17x17 px y la del contador al recuadro adivinado
    ; de 200x60, que es justo el fallo que las dos pulsaciones evitan.
    if (Abs(mmX - marcaF8X) < 20 || Abs(mmY - marcaF8Y) < 20) {
        Log("F8: las dos esquinas estan demasiado juntas (" . Abs(mmX - marcaF8X) . "x" . Abs(mmY - marcaF8Y) . "); marcado descartado")
        marcaF8X := ""
        marcaF8Y := ""
        return
    }
    btnX := (marcaF8X < mmX) ? marcaF8X : mmX
    btnY := (marcaF8Y < mmY) ? marcaF8Y : mmY
    btnAncho := Abs(mmX - marcaF8X)
    btnAlto  := Abs(mmY - marcaF8Y)
    marcaF8X := ""
    marcaF8Y := ""
    modoManual := true
    ; A partir de aqui manda la marca, no la plantilla. Sin apagar modoImagen
    ; las dos rutas de reubicacion por imagen (la del bloque de retos y la del
    ; chequeo de congelamiento) siguen activas y pisan btnX/btnY con la
    ; posicion de la plantilla SIN tocar btnAncho/btnAlto, mezclando la
    ; posicion detectada con el tamano marcado a mano: la zona resultante no
    ; corresponde ni al boton detectado ni al marcado. Es ademas lo que ya
    ; asumen el bloque 2 y ReiniciarSesionCompleta (lib\sesion.ahk).
    modoImagen := false
    botonUbicado := true
    cropPrevListo := false
    hashPrev := -1
    CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
    Log("F8 (2/2): boton manual en " . btnX . "," . btnY . " de " . btnAncho . "x" . btnAlto . " (reubicacion por imagen desactivada)")
return

; Cancela un marcado a medias (esquina 1/2 ya fijada). Va DENTRO del
; bloque #If, como el resto de F8/F10-F12.
$+F8::
    if (marcaF8X = "") {
        Log("Shift+F8: no habia ningun marcado a medias que cancelar")
        return
    }
    marcaF8X := ""
    marcaF8Y := ""
    Log("Shift+F8: marcado manual cancelado")
return

; Fuerza un re-escaneo completo e invalida los caches de posicion
$F10::
    reubicarYa := true
    ; Los DOS ejes de cada cache: dejar penY/quizY con el valor viejo
    ; emparejaria una x vacia con una y de la posicion anterior.
    penX  := ""
    penY  := ""
    quizX := ""
    quizY := ""
    fallosReubic := 0
    ; 'reubicarYa' por si solo unicamente abre la puerta al escaneo de RETOS,
    ; y la reubicacion del boton cuelga de "hubo reto en pantalla": sin reto
    ; -que es el caso normal cuando el usuario pulsa F10 porque la pagina
    ; scrolleo- el boton no se volvia a buscar NUNCA y el atajo no hacia lo
    ; que prometen la cabecera, el panel y el README.
    ; MarcarBotonPerdido es el punto unico que ya distingue modo manual
    ; (conserva la marca y avisa, para no colgar el bot) de modo imagen
    ; (botonUbicado := false obliga al BuscarBoton del bloque 2) e invalida
    ; el baseline del detector de congelamiento y el hash de actividad, que
    ; se sellaron con las coordenadas viejas.
    ; El texto se incrusta en las DOS plantillas de MarcarBotonPerdido
    ; ("Boton sin ubicar: X" y "...conservo la posicion marcada (a,b) aunque
    ;  X."), asi que tiene que encajar en ambas como oracion.
    Log("F10: forzando re-escaneo (retos + boton)")
    MarcarBotonPerdido("pediste un re-escaneo con F10")
return

$F11::
    autoAjuste := !autoAjuste
    ; La ventana de evaluacion en curso queda a caballo del cambio y no es
    ; medible: con el auto-ajuste apagado clicksVentana sigue subiendo pero
    ; MuestrearActividad sale antes de tocar muestras/cambios, asi que al
    ; reactivar se evaluaba de inmediato un periodo con dt de todo el rato
    ; apagado y ratio calculado sobre muestras de ANTES (o 0 muestras ->
    ; score 0), y se le restaba el 35% al brazo actual por una ventana que
    ; nadie midio. Se descarta entera.
    clicksVentana := 0
    tVentana := A_TickCount
    cambios  := 0
    muestras := 0
    hashPrev := -1
    quietas  := 0
    if (!autoAjuste)
        estActual := 2   ; mismo estado que arrancar con autoAjuste = false
    Log("F11: auto-ajuste " . (autoAjuste ? "ON" : "OFF") . " (ventana de evaluacion descartada)")
return

$F12::
    seg := (A_TickCount - tInicio) / 1000.0
    if (seg < 1)
        seg := 1
    s := "ESTADISTICAS: " . totalClicksOK . " clicks en " . Round(seg) . "s (" . Round(totalClicksOK / seg, 2) . "/s)"
    Loop, % estrategias.Length()
        s .= "`n  " . estrategias[A_Index].nombre . ": indice " . Round(estScore[A_Index], 2) . " en " . estVeces[A_Index] . " ventana(s)"
    s .= "`n  banderas aprendidas: " . aprendidas.Length() . " | resets: " . resetsBloqueo
    Log(s)
return

#If

; ============================================================
;  FUNCIONES LOCALES
;  El resto vive en lib\ (ver los #Include del final).
; ============================================================

; Bloquea mientras 'pausado' este activo (F9 lo alterna). No consume CPU.
EsperarSiPausado() {
    global pausado, tipX, tipY
    while (pausado) {
        ToolTip, PAUSADO - pulsa F9 para continuar, %tipX%, %tipY%
        Sleep, 200
    }
    ToolTip
}

; Un unico punto de emision de clicks: en modo seco (--dry-run) el bot
; detecta, decide y registra sin generar ni un voto, lo que permite depurar
; la maquina de estados entera sin arriesgar un bloqueo.
Clic(x, y) {
    global dryRun
    if (dryRun) {
        Log("[SECO] clic en " . x . "," . y, "debug")
        return
    }
    Click, %x%, %y%
}

; Muestrea la actividad de la zona del contador por TIEMPO (~10 veces por
; segundo), no una vez por click: HashZona cuesta ~7 ms y a una muestra por
; click mas que duplicaba el periodo de 35 ms. Ademas la densidad de muestreo
; sesgaba la comparacion entre estrategias.
MuestrearActividad(lx, ly, lw, lh) {
    global autoAjuste, hashPrev, tHash, muestras, cambios, quietas
    if (!autoAjuste)
        return
    ahora := A_TickCount
    if (ahora - tHash < 100)
        return
    ; Un hueco largo (escaneo, reto, reinicio) invalida la comparacion: el
    ; hash viejo es de antes y contaria como "cambio" sin que lo cause un click.
    if (ahora - tHash > 400)
        hashPrev := -1
    tHash := ahora
    h := HashZona(lx, ly, lw, lh)
    if (hashPrev = -1) {
        hashPrev := h        ; no cuentes esta muestra: deflactaria el ratio
        return
    }
    muestras++
    if (h != hashPrev) {
        cambios++
        quietas := 0
    } else {
        quietas++
    }
    hashPrev := h
}

; Lee config.ini con un DEFECTO. Si el fichero no existe, IniRead devuelve
; el defecto (no "ERROR"), asi que el script arranca igual sin configuracion.
Cfg(sec, clave, defecto) {
    global cfgFile
    IniRead, v, % cfgFile, % sec, % clave, % defecto
    return v
}

; Como Cfg pero numerico. Tolera coma decimal (teclado espanol) y NO deja
; que un valor mal escrito se convierta en 0 en silencio.
CfgNum(sec, clave, defecto) {
    v := Cfg(sec, clave, defecto)
    v := StrReplace(v, ",", ".")
    if v is not number
        return defecto
    return v + 0
}

; Como Cfg pero booleano. En AHK v1 la cadena "false" es VERDADERA en un if,
; asi que hay que sanearla explicitamente.
CfgBool(sec, clave, defecto) {
    v := Cfg(sec, clave, defecto ? 1 : 0)
    v := Trim(v)
    return !(v = 0 || v = "false" || v = "no" || v = "off" || v = "")
}

; Avisa si las plantillas se capturaron en otra pantalla. Sin esto, el unico
; sintoma es "No se encontro el boton", que parece un problema de la pagina.
ComprobarEntornoPlantillas() {
    meta := A_ScriptDir . "\images\captura.ini"
    IniRead, capPant, %meta%, entorno, pantalla, SIN_METADATOS
    actual := A_ScreenWidth . "x" . A_ScreenHeight
    if (capPant = "SIN_METADATOS" || capPant = "" || capPant = "ERROR") {
        Log("AVISO: las plantillas no traen metadatos de captura.")
        Log("       Las del repo se capturaron en 3840x2160 al 150%; tu pantalla es " . actual . ".")
        Log("       Si no encuentra el boton, recapturalas con capturar_suiza.ahk.")
        return false
    }
    if (capPant != actual) {
        Log("AVISO: plantillas capturadas en " . capPant . " y tu pantalla es " . actual . ": NO casaran.")
        Log("       Recapturalas con capturar_suiza.ahk (ImageSearch no escala las imagenes).")
        return false
    }
    ; La RESOLUCION no distingue la escala: AHK es DPI-aware, asi que
    ; A_ScreenWidth son pixeles FISICOS y da 3840 tanto al 100% como al 150%.
    ; El DPI es el unico dato que separa esos dos casos, y ese es justamente
    ; el caso en que la pagina se dibuja a otro tamano y ninguna plantilla
    ; casa. El capturador ya escribia la clave; nadie la leia.
    IniRead, capDpi, %meta%, entorno, dpi, 0
    ; Saneado explicito: en AHK v1 una clave corrupta ("abc") mas 0 da cadena
    ; vacia y la comparacion se evaluaria en silencio.
    if capDpi is not integer
        capDpi := 0
    if (capDpi > 0 && capDpi != A_ScreenDPI) {
        Log("AVISO: plantillas capturadas a " . capDpi . " DPI y tu Windows esta a " . A_ScreenDPI . " DPI: NO casaran.")
        Log("       Misma resolucion pero distinta escala = la pagina se dibuja a otro tamano.")
        Log("       Recapturalas con capturar_suiza.ahk.")
        return false
    }
    Log("Plantillas capturadas en " . capPant . " a " . (capDpi > 0 ? capDpi . " DPI" : "DPI desconocido") . ", coincide con la pantalla actual", "debug")
    return true
}

; Zona donde aparece la etiqueta "+1 xN" (encima y alrededor del boton).
; Acotada al escritorio VIRTUAL, no al monitor primario.
CalcularZonaContador(fx, fy, w, h, ByRef lx1, ByRef ly1, ByRef lx2, ByRef ly2) {
    global vsX, vsY, vsW, vsH
    lx1 := fx - Round(w * 0.5)
    ly1 := fy - Round(h * 2.0)
    lx2 := fx + w + Round(w * 0.5)
    ly2 := fy + h
    if (lx1 < vsX)
        lx1 := vsX
    if (ly1 < vsY)
        ly1 := vsY
    if (lx2 > vsX + vsW)
        lx2 := vsX + vsW
    if (ly2 > vsY + vsH)
        ly2 := vsY + vsH
}

; Guarda la posicion encontrada para el arranque instantaneo siguiente.
; Ademas SELLA la geometria de la ventana de Edge en ese momento: mientras
; la ventana no cambie, esta posicion sigue siendo valida aunque la imagen
; del boton deje de reconocerse (ver el bloque de reubicacion del bucle).
GuardarPos(archivo, x, y, ruta) {
    IniWrite, %x%, %archivo%, boton, x
    IniWrite, %y%, %archivo%, boton, y
    IniWrite, %ruta%, %archivo%, boton, ruta
    ; El sello NO se guarda en el .ini: lleva el hwnd dentro y el hwnd cambia
    ; en cada ejecucion, asi que fuera de la sesion no sirve para nada.
    btnSello := SelloVentanaEdge()
    avisoTapado := false
}

; Huella de la ventana de Edge: "hwnd:x,y,ancho,alto". Es lo que decide si
; una posicion de boton aprendida sigue siendo valida, porque la maquetacion
; de mucho.click es responsive al TAMANO DE VENTANA: si la ventana no cambia,
; el boton no se mueve.
;
; EL HWND FORMA PARTE DEL SELLO A PROPOSITO. Sin el, una ventana InPrivate
; NUEVA abierta por un reinicio de sesion daria el MISMO sello que la vieja
; (las dos se abren maximizadas, misma posicion y tamano) y el bot daria por
; buena una posicion aprendida en una pagina que aun no ha cargado -o que
; esta mostrando la verificacion de Cloudflare-. Con el hwnd dentro, una
; ventana distinta nunca casa y el bot vuelve a localizar el boton, que es
; lo correcto tras un reinicio.
;
; Devuelve "" si no se puede leer (ventana muerta o minimizada), y "" nunca
; casa con nada: ante la duda, la posicion no se da por valida.
SelloVentanaEdge() {
    if (edgeHwnd = 0 || !WinExist("ahk_id " . edgeHwnd))
        return ""
    WinGetPos, sx, sy, sw, sh, ahk_id %edgeHwnd%
    if (sw = "" || sw < 1)
        return ""
    return edgeHwnd . ":" . sx . "," . sy . "," . sw . "," . sh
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

; Limpieza de las TRES salidas (ESC, fin del bucle, bloqueo por IP):
; libera GDI+, cierra el log y borra los temporales.
Salir(motivo := "", codigo := 0) {
    global gdipToken, cropPrevFile, dirApre
    ToolTip
    CerrarLog()
    CerrarGdiPlus()
    FileDelete, %cropPrevFile%
    FileDelete, % A_Temp . "\click_suiza_fase.txt"
    if (dirApre != "")
        FileDelete, % dirApre . "\_tmp_*.png"
    return 0
}

; ============================================================
;  LIBRERIAS
;  #Include es directiva de tiempo de CARGA, asi que estos ficheros
;  pueden ir al final (tras ExitApp y los hotkeys) sin alterar la
;  seccion auto-ejecutable. Solo contienen funciones.
;  INVARIANTE: cualquier 'global' de ambito de script debe declararse
;  ARRIBA, antes de estos #Include; la condicion de super-global en
;  AHK v1 es TEXTUAL, no temporal.
; ============================================================
#Include %A_ScriptDir%\lib\log.ahk         ; Log, Fase, PanelEstado, CerrarLog
#Include %A_ScriptDir%\lib\gdi.ahk         ; GDI+: hash, captura, recorte, medicion
#Include %A_ScriptDir%\lib\deteccion.ahk   ; RectEdge, PrepararRecorte, DetectarPlantilla
#Include %A_ScriptDir%\lib\sesion.ahk      ; Edge: buscar, activar, reiniciar sesion InPrivate
#Include %A_ScriptDir%\lib\retos.ahk       ; Penalti y prueba de banderas
#Include %A_ScriptDir%\lib\bandit.ahk      ; Seleccion de estrategia (epsilon-greedy)
