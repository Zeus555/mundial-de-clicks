; ============================================================
;  Capturador de imagenes de referencia
;  1 = Boton Suiza                     -> images\suiza_btn.png
;  2 = Porteria del PENALTI            -> images\penalti.png
;  3 = Card completo del reto banderas -> images\prueba_bandera.png
;
;  Captura con la ventana MAXIMIZADA (igual que corre el bot). AHK es
;  DPI-aware, asi que los pixeles coinciden con los de ImageSearch.
;
;  Marcado por defecto con F8 (no toca la pagina). El clic izquierdo
;  sigue valiendo como alternativa, pero VOTA de verdad y su animacion
;  puede quedar horneada dentro de la plantilla.
;
;  Tras guardar valida la plantilla buscandola en el escritorio virtual
;  completo (multi-monitor) y anota la huella del entorno en
;  images\captura.ini, para poder avisar a quien clone el repo con otra
;  resolucion o escala de que las plantillas no son suyas.
;
;  DOS COSAS QUE CONVIENE SABER:
;
;  1. images\captura.ini SI esta versionado (no esta en .gitignore): las
;     plantillas del repo viajan con su huella para que el aviso de
;     arranque de click_suiza.ahk pueda ser categorico tambien en un clon
;     recien hecho. Este script lo sobreescribe con TU entorno en cuanto
;     capturas, asi que git lo marcara como modificado: es lo esperado y
;     lo deseable (a partir de ahi la comparacion es contra tu equipo).
;
;  2. La validacion de aqui NO es lo que hace el bot: aqui se busca la
;     imagen COMPLETA y el bot busca solo su recorte anclado (*_det.png).
;     Por eso el aviso de fallo no puede afirmar que "el bot tampoco la
;     va a encontrar": un cambio en la pagina FUERA de ese recorte tumba
;     esta comprobacion y no al bot. La tolerancia si llega hasta *90,
;     que es el tope del bot, para no suspender plantillas que el bot si
;     encontraria -- pero acotada a la zona marcada, porque una pasada
;     con tolerancia sobre la pantalla entera tarda MINUTOS (medido).
; ============================================================

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
SetWorkingDir, %A_ScriptDir%
SetBatchLines, -1

; SetWinDelay por defecto = 100 ms DESPUES DE CADA WinMove, y
; MarcoActualizar() mueve 4 ventanas por vuelta del bucle: con el valor
; por defecto cada iteracion costaria ~400 ms, el marco iria a tirones y
; F8 solo se muestrearia unas 2 veces por segundo. -1 = sin espera.
SetWinDelay, -1

; OJO: ImageSearch usa CoordMode Pixel, y su valor por defecto en v1 NO
; es Screen sino relativo a la VENTANA ACTIVA. Sin esta linea la region
; de busqueda de ValidarPlantilla() se interpretaria contra la ventana
; activa y la validacion buscaria en una zona equivocada (o daria
; ErrorLevel 2). click_suiza.ahk la fija igual.
CoordMode, Pixel, Screen
CoordMode, Mouse, Screen
CoordMode, ToolTip, Screen

; Escritorio virtual completo (SM_XVIRTUALSCREEN 76 / 77 / 78 / 79).
; Nunca usar 0,0,A_ScreenWidth,A_ScreenHeight: en multi-monitor deja
; fuera los monitores a la izquierda o por encima del principal.
SysGet, vsX, 76
SysGet, vsY, 77
SysGet, vsW, 78
SysGet, vsH, 79

; El marco de seleccion en vivo (4 barras finas, click-through)
marcoListo := false
hMarcoT := 0
hMarcoB := 0
hMarcoL := 0
hMarcoR := 0

OnExit, AlSalirCaptura

; GDI+ es obligatorio: GuardarZonaPNG() falla sin token y el unico
; sintoma seria un "No se pudo guardar la imagen" sin mas pista.
gdipToken := IniciarGdiPlus()
if (!gdipToken) {
    MsgBox, 4144, Error, No se pudo iniciar GDI+.`nSin GDI+ no se puede guardar la captura.
    ExitApp
}

IfNotExist, %A_ScriptDir%\images
    FileCreateDir, %A_ScriptDir%\images

opciones := "1 = Boton SUIZA (bandera del boton de votar)`n"
opciones .= "2 = Porteria del PENALTI (recuadro completo con el guante)`n"
opciones .= "3 = Reto de banderas: CARD COMPLETO (encabezado + las 3 banderas)`n`n"
opciones .= "Se marca con F8 (recomendado). Esc cancela."

InputBox, modo, Capturar imagenes, %opciones%`n`nEscribe el numero de opcion:, , 480, 320
if (ErrorLevel || modo = "")
    ExitApp

if (modo = 1) {
    CapturarUna(A_ScriptDir . "\images\suiza_btn.png", "boton SUIZA completo")
} else if (modo = 2) {
    CapturarUna(A_ScriptDir . "\images\penalti.png", "recuadro COMPLETO de la porteria (con el guante)")
} else if (modo = 3) {
    CapturarUna(A_ScriptDir . "\images\prueba_bandera.png", "CARD COMPLETO del reto (desde el encabezado 'QUE SELECCION ES' hasta abajo de las 3 banderas)")
} else {
    MsgBox, 4144, Error, Opcion no valida: %modo%
}
ExitApp

; ------------------------------------------------------------
AlSalirCaptura:
    MarcoOcultar()
    if (gdipToken)
        CerrarGdiPlus()
ExitApp
return

; ------------------------------------------------------------
;  FUNCIONES
; ------------------------------------------------------------

; NOTA: lib\gdi.ahk no llama a Log() (lo dice su cabecera), asi que este
; script no necesita definir un Log() de relleno para el #Include. Si
; algun dia gdi.ahk empieza a loguear, hara falta anadirlo aqui.

; ------------------------------------------------------------
; Espera a que el usuario marque un punto de la pantalla.
;   F8              -> metodo por defecto, no toca la pagina
;   clic izquierdo  -> alternativa avisada: el clic pasa a la pagina
;                      y sobre el boton de votar VOTA de verdad
;   Esc             -> cancela
; Si dibujarMarco es true pinta el rectangulo en vivo desde (ax, ay).
; Devuelve true si se marco, false si se cancelo.
EsperarMarca(ByRef mx, ByRef my, etiqueta, dibujarMarco := false, ax := 0, ay := 0) {
    Loop {
        MouseGetPos, cx, cy
        if (dibujarMarco)
            MarcoActualizar(ax, ay, cx, cy)
        info := etiqueta . "`nX=" . cx . "   Y=" . cy
        if (dibujarMarco) {
            ancho := (cx > ax) ? (cx - ax + 1) : (ax - cx + 1)
            alto  := (cy > ay) ? (cy - ay + 1) : (ay - cy + 1)
            info .= "`nSeleccion: " . ancho . " x " . alto
        }
        info .= "`n[F8] marcar    [Esc] cancelar"
        ToolTip, %info%, % cx + 24, % cy + 24
        if (GetKeyState("F8", "P")) {
            mx := cx
            my := cy
            KeyWait, F8
            ToolTip
            return true
        }
        if (GetKeyState("Escape", "P")) {
            KeyWait, Escape
            ToolTip
            return false
        }
        ; alternativa: clic izquierdo (no se suprime, llega a la pagina)
        if (GetKeyState("LButton", "P")) {
            mx := cx
            my := cy
            KeyWait, LButton
            ToolTip
            return true
        }
        Sleep, 15
    }
}

; ------------------------------------------------------------
; Crea las 4 barras del marco de seleccion. Sin borde, siempre
; encima y click-through (+E0x20 = WS_EX_TRANSPARENT) para no
; robarle el raton ni el clic a la pagina.
MarcoCrear() {
    global hMarcoT, hMarcoB, hMarcoL, hMarcoR, marcoListo
    if (marcoListo)
        return
    Gui, MarcoT:New
    Gui, MarcoT:+AlwaysOnTop -Caption +ToolWindow +E0x20 +HwndhMarcoT
    Gui, MarcoT:Color, FF3B30
    Gui, MarcoT:Show, NoActivate x0 y0 w1 h1

    Gui, MarcoB:New
    Gui, MarcoB:+AlwaysOnTop -Caption +ToolWindow +E0x20 +HwndhMarcoB
    Gui, MarcoB:Color, FF3B30
    Gui, MarcoB:Show, NoActivate x0 y0 w1 h1

    Gui, MarcoL:New
    Gui, MarcoL:+AlwaysOnTop -Caption +ToolWindow +E0x20 +HwndhMarcoL
    Gui, MarcoL:Color, FF3B30
    Gui, MarcoL:Show, NoActivate x0 y0 w1 h1

    Gui, MarcoR:New
    Gui, MarcoR:+AlwaysOnTop -Caption +ToolWindow +E0x20 +HwndhMarcoR
    Gui, MarcoR:Color, FF3B30
    Gui, MarcoR:Show, NoActivate x0 y0 w1 h1

    marcoListo := true
}

; Coloca las 4 barras sobre el rectangulo (x1,y1)-(x2,y2).
; Las barras van POR DENTRO del rectangulo, asi que quedarian dentro
; de la captura: hay que ocultarlas antes de capturar (MarcoOcultar).
MarcoActualizar(x1, y1, x2, y2) {
    global hMarcoT, hMarcoB, hMarcoL, hMarcoR, marcoListo
    if (!marcoListo)
        return
    g := 2
    rx1 := (x1 < x2) ? x1 : x2
    ry1 := (y1 < y2) ? y1 : y2
    rx2 := (x1 > x2) ? x1 : x2
    ry2 := (y1 > y2) ? y1 : y2
    rw := rx2 - rx1 + 1
    rh := ry2 - ry1 + 1
    gx := (rw < 2 * g) ? 1 : g
    gy := (rh < 2 * g) ? 1 : g
    by := ry2 - gy + 1
    rxr := rx2 - gx + 1
    WinMove, ahk_id %hMarcoT%, , %rx1%, %ry1%, %rw%, %gy%
    WinMove, ahk_id %hMarcoB%, , %rx1%, %by%,  %rw%, %gy%
    WinMove, ahk_id %hMarcoL%, , %rx1%, %ry1%, %gx%, %rh%
    WinMove, ahk_id %hMarcoR%, , %rxr%, %ry1%, %gx%, %rh%
}

; Oculta marco y ToolTip. Llamar SIEMPRE antes de capturar, con un
; Sleep detras para que el compositor los borre de la pantalla.
MarcoOcultar() {
    global marcoListo
    ToolTip
    if (!marcoListo)
        return
    Gui, MarcoT:Hide
    Gui, MarcoB:Hide
    Gui, MarcoL:Hide
    Gui, MarcoR:Hide
}

; ------------------------------------------------------------
; Busca una plantilla recien guardada. Escala la tolerancia hasta el
; tope que alcanza el bot, para no declarar invalida una plantilla que
; el bot SI encontraria.
;
; POR QUE HASTA *90: esta validacion no hace lo mismo que el bot. El bot
; busca el RECORTE (*_det.png) con tolBoton (defecto 50) y reintenta
; sumando reintentoTol (40), o sea hasta *90; el penalti y el quiz van a
; *60. Quedarse en *40, como se hacia antes, era MAS estricto que la
; deteccion real: toda plantilla que solo casara entre 41 y 90 se
; declaraba mala y el usuario recapturaba algo que estaba bien.
;
; POR QUE DOS AMBITOS DISTINTOS, y esto NO es un capricho:
;   *0  -> escritorio virtual COMPLETO. La comparacion exacta es barata
;          (medido aqui: 109 ms sobre 3840x2160 y 218 ms sobre los
;          11040x2160 de tres monitores) y responde "esta ahi tal cual",
;          este en el monitor que este.
;   *40 y *90 -> SOLO la zona que el usuario acaba de marcar, mas un
;          margen. ImageSearch con tolerancia compara pixel a pixel, y
;          el pixel (0,0) de una plantilla puede ser poco distintivo
;          (el de suiza_btn.png es 5,13,8, casi negro): sobre un
;          escritorio oscuro casi todo entra en la banda +-40 y cada
;          candidato dispara la comparacion completa. MEDIDO en esta
;          maquina: esa misma pasada *40 sobre la pantalla primaria
;          entera tarda 143 SEGUNDOS. Acotada a la zona marcada es
;          instantanea -- y ademas es la pregunta correcta, porque la
;          plantilla se acaba de capturar justo ahi.
; Sin zona (parametros vacios) NO se hacen las pasadas con tolerancia:
; mas vale un "no lo se" en 200 ms que colgar el capturador varios
; minutos.
;
; Devuelve {ok, txt}.
ValidarPlantilla(ruta, etiqueta, zx1 := "", zy1 := "", zx2 := "", zy2 := "") {
    global vsX, vsY, vsW, vsH
    ; plan B si SysGet no devolvio nada: el monitor primario. Sin esto,
    ; un vsW vacio daria la region 0,0,0,0 y un "ERROR de busqueda"
    ; enigmatico en vez de una validacion util.
    if (vsW = "" || vsH = "" || vsW < 1 || vsH < 1) {
        vx1 := 0
        vy1 := 0
        vx2 := A_ScreenWidth
        vy2 := A_ScreenHeight
    } else {
        vx1 := vsX + 0
        vy1 := vsY + 0
        vx2 := vsX + vsW
        vy2 := vsY + vsH
    }

    ; Zona esperada = lo que se acaba de marcar, con margen y acotada al
    ; escritorio virtual (una region invertida daria ErrorLevel 2).
    hayZona := false
    ex1 := 0
    ey1 := 0
    ex2 := 0
    ey2 := 0
    if (zx1 != "" && zy1 != "" && zx2 != "" && zy2 != "") {
        margen := 80
        ex1 := (zx1 - margen < vx1) ? vx1 : zx1 - margen
        ey1 := (zy1 - margen < vy1) ? vy1 : zy1 - margen
        ex2 := (zx2 + margen > vx2) ? vx2 : zx2 + margen
        ey2 := (zy2 + margen > vy2) ? vy2 : zy2 + margen
        hayZona := (ex2 - ex1 > 0 && ey2 - ey1 > 0)
    }

    t := A_TickCount
    ImageSearch, fx, fy, %vx1%, %vy1%, %vx2%, %vy2%, *0 %ruta%
    err := ErrorLevel          ; ErrorLevel se pisa en el comando siguiente
    tol := 0
    if (err = 1 && hayZona) {
        ImageSearch, fx, fy, %ex1%, %ey1%, %ex2%, %ey2%, *40 %ruta%
        err := ErrorLevel
        tol := 40
    }
    if (err = 1 && hayZona) {
        ImageSearch, fx, fy, %ex1%, %ey1%, %ex2%, %ey2%, *90 %ruta%
        err := ErrorLevel
        tol := 90
    }
    ms := A_TickCount - t
    if (err = 2)
        return {ok: false, txt: etiqueta . ": ERROR de busqueda (region invalida o PNG ilegible)"}
    if (err = 0) {
        ; cuanta tolerancia hizo falta es el dato util: *0 = clavada,
        ; *90 = casa por los pelos (y el bot no llega mas lejos)
        extra := " [exacta]"
        if (tol > 0)
            extra := " [hizo falta tolerancia *" . tol . ", en la zona marcada]"
        return {ok: true, txt: etiqueta . ": ENCONTRADA en X=" . fx . " Y=" . fy . " (" . ms . " ms)" . extra}
    }
    hasta := "exacta en todo el escritorio"
    if (hayZona)
        hasta .= " y hasta *90 en la zona marcada"
    return {ok: false, txt: etiqueta . ": NO se encontro en pantalla (" . ms . " ms, " . hasta . ")"}
}

; ------------------------------------------------------------
; Captura la region marcada con dos puntos y la guarda en outFile.
; Devuelve true si se guardo bien.
CapturarUna(outFile, queEs) {
    titulo := "Capturar: " . queEs
    txt := "Vas a capturar: " . queEs . "`n`n"
    txt .= "1. Pulsa OK`n"
    txt .= "2. Lleva el raton a la esquina SUPERIOR-IZQUIERDA y pulsa F8`n"
    txt .= "3. Lleva el raton a la esquina INFERIOR-DERECHA y pulsa F8`n`n"
    txt .= "F8 es el metodo recomendado: no toca la pagina.`n`n"
    txt .= "AVISO: el clic izquierdo tambien marca, pero el clic NO se`n"
    txt .= "suprime: llega a la pagina. Si marcas sobre el boton de votar,`n"
    txt .= "el voto se emite de verdad y la animacion '+1 xN' puede quedar`n"
    txt .= "horneada dentro de la plantilla y arruinarla en silencio.`n`n"
    txt .= "Captura con la ventana MAXIMIZADA y sin animaciones en curso.`n"
    txt .= "Esc cancela en cualquier momento."
    MsgBox, 64, %titulo%, %txt%

    Sleep, 300
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    if (!EsperarMarca(x1, y1, "Marca la esquina SUPERIOR-IZQUIERDA")) {
        MsgBox, 48, Cancelado, Captura cancelada.
        return false
    }

    ; Huella del entorno (R3): la ventana del juego es la que hay BAJO EL
    ; CURSOR en la primera marca. No vale la ventana activa: en el MsgBox
    ; de instrucciones la activa es el propio MsgBox.
    winId := 0
    cW := 0
    cH := 0
    MouseGetPos, , , winId
    if (winId)
        WinGetPos, , , cW, cH, ahk_id %winId%

    MarcoCrear()
    MarcoActualizar(x1, y1, x1, y1)
    Sleep, 200   ; antirrebote: que un F8 mantenido no marque las dos esquinas
    if (!EsperarMarca(x2, y2, "Marca la esquina INFERIOR-DERECHA", true, x1, y1)) {
        MarcoOcultar()
        MsgBox, 48, Cancelado, Captura cancelada.
        return false
    }

    ; TRAMPA: las 4 barras del marco se pintan DENTRO del rectangulo que
    ; vamos a capturar. Ocultarlas (y el ToolTip) AHORA, antes de
    ; capturar, y dar tiempo al compositor a borrarlas de la pantalla.
    MarcoOcultar()
    Sleep, 150

    if (x1 > x2) {
        temp := x1
        x1 := x2
        x2 := temp
    }
    if (y1 > y2) {
        temp := y1
        y1 := y2
        y2 := temp
    }

    ; +1: las dos esquinas marcadas son INCLUSIVAS. Sin el +1 se perdia
    ; la ultima columna y la ultima fila de la seleccion.
    width  := x2 - x1 + 1
    height := y2 - y1 + 1

    if (width < 10 || height < 5) {
        MsgBox, 4144, Error, La seleccion es demasiado pequena (%width%x%height%).`nIntentalo de nuevo.
        return false
    }

    ; Captura nativa con GDI+ (antes: script PowerShell temporal, ~202 ms
    ; solo de arranque del proceso). AHK ya es DPI-aware, asi que el
    ; SetProcessDPIAware que justificaba PowerShell ya no hace falta.
    ;
    ; COMPROBADO en la maquina de referencia (4K a escala 150%):
    ;   A_ScreenWidth = 3840        (no 2560: no hay virtualizacion)
    ;   GetDeviceCaps DESKTOPHORZRES = HORZRES = 3840
    ;   GetProcessDpiAwareness = 1 (SYSTEM_DPI_AWARE)
    ; Es decir, el proceso ve PIXELES FISICOS, los mismos que lee
    ; ImageSearch. Si alguien "restaura" la captura por PowerShell,
    ; volveria a pagar ~200 ms de arranque de proceso sin ganar nada.
    if (!GuardarZonaPNG(x1, y1, width, height, outFile)) {
        MsgBox, 4144, Error, No se pudo guardar la imagen:`n%outFile%`n`nRevisa los permisos de la carpeta.
        return false
    }

    ; ---- R3: huella del entorno en images\captura.ini ----
    iniFile  := A_ScriptDir . "\images\captura.ini"
    pantalla := A_ScreenWidth . "x" . A_ScreenHeight
    ventana  := (cW > 0 && cH > 0) ? (cW . "x" . cH) : "desconocida"
    dpi      := A_ScreenDPI
    ; ErrorLevel se pisa en cada comando: recogerlo justo detras de cada
    ; IniWrite. Sin esto el MsgBox final afirmaria que el entorno quedo
    ; anotado aunque la escritura hubiese fallado.
    IniWrite, %pantalla%, %iniFile%, entorno, pantalla
    errIni := ErrorLevel
    IniWrite, %ventana%,  %iniFile%, entorno, ventana
    errIni := errIni || ErrorLevel
    IniWrite, %dpi%,      %iniFile%, entorno, dpi
    errIni := errIni || ErrorLevel

    ; ---- Validacion inmediata: buscar lo recien capturado ----
    ; Se le pasa la zona marcada: las pasadas con tolerancia se acotan a
    ; ella (ver ValidarPlantilla; sobre el escritorio entero costarian
    ; minutos, esta medido).
    Sleep, 150
    rImg := ValidarPlantilla(outFile, "Imagen completa", x1, y1, x2, y2)
    okTodo := rImg.ok

    ; El bot NO busca la imagen entera en runtime, busca su recorte de
    ; 160x36 (*_det.png). Validarlo tambien, avisando si el que hay en
    ; disco es el de la captura ANTERIOR (el bot lo regenera al arrancar).
    ; El recorte es un trozo de esta misma imagen, asi que cae dentro de
    ; la zona marcada y sirve la misma acotacion.
    SplitPath, outFile, , dirImg, , baseImg
    det := dirImg . "\" . baseImg . "_det.png"
    lineaDet := "Recorte de deteccion: no existe todavia (el bot lo genera al arrancar)"
    if FileExist(det) {
        dw := 0
        dh := 0
        TamanoImagen(det, dw, dh)
        FileGetTime, tImg, %outFile%, M
        FileGetTime, tDet, %det%, M
        rDet := ValidarPlantilla(det, "Recorte de deteccion (" . dw . "x" . dh . ")", x1, y1, x2, y2)
        lineaDet := rDet.txt
        if (tDet < tImg)
            lineaDet .= "`n   OJO: es el recorte de la captura ANTERIOR; el bot lo regenerara al arrancar."
        else
            okTodo := okTodo && rDet.ok
    }

    res := "Guardada:`n" . outFile . "`n`n"
    res .= "Region: X=" . x1 . " Y=" . y1 . "  Ancho=" . width . " Alto=" . height . "`n`n"
    res .= (errIni ? "AVISO: NO se pudo escribir images\captura.ini" : "Entorno anotado en images\captura.ini") . "`n"
    res .= "   pantalla = " . pantalla . "`n"
    res .= "   ventana  = " . ventana . "`n"
    res .= "   dpi      = " . dpi . "`n`n"
    res .= "VALIDACION (*0 en el escritorio virtual completo; *40 y *90 en la zona marcada)`n"
    res .= "   " . rImg.txt . "`n"
    res .= "   " . lineaDet
    if (!okTodo) {
        ; NO afirmar "el bot tampoco la va a encontrar": esta comprobacion
        ; busca la IMAGEN COMPLETA y el bot busca solo su recorte anclado,
        ; asi que un cambio en la pagina FUERA de ese recorte la tumba a
        ; ella y no al bot. Decirlo categoricamente mandaba a recapturar
        ; plantillas que estaban bien.
        res .= "`n`nNo he reencontrado la IMAGEN COMPLETA: ni exacta en todo el escritorio,`n"
        res .= "ni con tolerancia *90 en la zona que acabas de marcar.`n"
        res .= "OJO: el bot no busca la imagen completa, busca su recorte anclado`n"
        res .= "(*_det.png, como mucho 160x36), asi que un cambio en la pagina FUERA`n"
        res .= "de ese recorte (el contador, una animacion, un boton resaltado) tumba`n"
        res .= "esta comprobacion y no al bot.`n"
        res .= "Aun asi, lo mas probable es que la captura este mal. Repitela:`n"
        res .= " - con la ventana del juego MAXIMIZADA`n"
        res .= " - sin animaciones en curso (espera a que se pare el '+1 xN')`n"
        res .= " - sin nada encima de la zona (ToolTips, notificaciones, otra ventana)`n"
        res .= " - marcando con F8, no con el clic"
        MsgBox, 48, Imagen capturada (con avisos), %res%
        return false
    }
    MsgBox, 64, Imagen capturada, %res%
    return true
}

; ------------------------------------------------------------
#Include %A_ScriptDir%\lib\gdi.ahk
