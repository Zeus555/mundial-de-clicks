; ============================================================
;  Deteccion de plantillas por ImageSearch (recorte anclado)
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
;
;  Un unico patron de deteccion: DetectarPlantilla() resuelve
;  "cache -> escaneo -> actualizar cache" en un solo sitio; BuscarRapido,
;  BuscarBoton y los manejadores de retos son envoltorios sobre ella.
; ============================================================


; ============================================================
;  GEOMETRIA (escritorio virtual)
; ============================================================

; Rectangulo del ESCRITORIO VIRTUAL completo (todos los monitores).
; A_ScreenWidth/A_ScreenHeight describen SOLO el monitor primario: con la
; ventana en un monitor secundario a la derecha (x = 3840) o a la izquierda
; (x = -3840) recortar contra ellos deja regiones de ancho 0 y el
; ImageSearch busca en la nada, en silencio. vsX/vsY/vsW/vsH los calcula
; click_suiza.ahk con SysGet 76/77/78/79.
RectEscritorio(ByRef x1, ByRef y1, ByRef x2, ByRef y2) {
    global vsX, vsY, vsW, vsH
    if (vsX = "" || vsY = "" || vsW = "" || vsH = "" || vsW < 1 || vsH < 1) {
        ; sin datos del escritorio virtual: plan B, el monitor primario
        x1 := 0
        y1 := 0
        x2 := A_ScreenWidth
        y2 := A_ScreenHeight
        return
    }
    x1 := vsX + 0
    y1 := vsY + 0
    x2 := vsX + vsW
    y2 := vsY + vsH
}

; Acota un rectangulo cualquiera al escritorio virtual (respeta coordenadas
; negativas de los monitores a la izquierda / arriba del primario).
AcotarAEscritorio(ByRef x1, ByRef y1, ByRef x2, ByRef y2) {
    lx := 0
    ly := 0
    rx := 0
    ry := 0
    RectEscritorio(lx, ly, rx, ry)
    if (x1 < lx)
        x1 := lx
    if (y1 < ly)
        y1 := ly
    if (x2 > rx)
        x2 := rx
    if (y2 > ry)
        y2 := ry
}

; Rectangulo de la ventana de Edge, acotado al escritorio virtual.
; Si la ventana no existe o esta minimizada, WinGetPos no devuelve nada
; (o devuelve tamano 0): en ese caso se deja 0,0,0,0 y se avisa UNA sola
; vez, porque los llamadores estan en el bucle caliente.
RectEdge(hwnd, ByRef x1, ByRef y1, ByRef x2, ByRef y2) {
    ; un static por CAUSA: con uno solo, el primer aviso que saltara
    ; silenciaria para siempre al otro, que es un fallo distinto.
    static avisoSinGeo := false
    static avisoFuera  := false
    WinGetPos, eX, eY, eW, eH, ahk_id %hwnd%
    if (eX = "" || eW = "" || eW < 1 || eH < 1) {
        x1 := 0
        y1 := 0
        x2 := 0
        y2 := 0
        if (!avisoSinGeo) {
            avisoSinGeo := true
            Log("RectEdge: la ventana no tiene geometria (inexistente o minimizada); region vacia")
        }
        return
    }
    x1 := eX
    y1 := eY
    x2 := eX + eW
    y2 := eY + eH
    AcotarAEscritorio(x1, y1, x2, y2)
    if (x2 - x1 < 1 || y2 - y1 < 1) {
        x1 := 0
        y1 := 0
        x2 := 0
        y2 := 0
        if (!avisoFuera) {
            avisoFuera := true
            Log("RectEdge: la ventana queda fuera del escritorio virtual; region vacia")
        }
    }
}


; ============================================================
;  RECORTE DE DETECCION (imagen completa -> recorte anclado)
; ============================================================

; Prepara el recorte de deteccion de una imagen: lo genera si falta o si
; la imagen fuente cambio. Devuelve:
; {ok, img, det, dx, dy, w, h, dw, dh}
;   img = imagen completa | det = recorte | dx,dy = desfase del recorte
;   w,h = tamano imagen completa | dw,dh = tamano recorte
PrepararRecorte(img) {
    SplitPath, img, nombreImg, dir, , base
    det  := dir . "\" . base . "_det.png"
    info := dir . "\" . base . "_det.ini"
    IniciarGdiPlus()   ; idempotente: por si se llama antes del arranque normal
    necesita := (!FileExist(det) || !FileExist(info))
    if (!necesita) {
        FileGetTime, tImg,  %img%,  M
        FileGetTime, tDet,  %det%,  M
        FileGetTime, tInfo, %info%, M
        ; El .ini se escribe DESPUES del png, asi que tras una generacion
        ; buena tInfo >= tDet. Si el .ini quedo mas VIEJO que el recorte es
        ; que aquella generacion se quedo a medias (el png se escribio y el
        ; .ini no) y el par esta desparejado: el desfase no corresponde a
        ; ese recorte. Antes solo se miraba la fecha del png, asi que ese
        ; desparejamiento no se regeneraba nunca.
        necesita := (tImg > tDet || tImg > tInfo || tInfo < tDet)
    }
    if (necesita) {
        t := A_TickCount
        okGen := GenerarRecorte(img, det, info)
        Log("Recorte deteccion " . nombreImg . ": " . (okGen ? "generado" : "FALLO") . " (" . (A_TickCount - t) . " ms)")
        if (!okGen)
            return {ok: false}
    }
    sdx := 0
    sdy := 0
    if (!LeerDesfaseRecorte(info, sdx, sdy)) {
        ; Un .ini incoherente es un fallo SILENCIOSO: la plantilla se sigue
        ; encontrando, pero el origen sale desplazado por la diferencia
        ; entre el ancla vieja y la nueva y se clickea fuera de sitio.
        ; Regenerar cuesta unos ms y solo pasa una vez.
        Log("Recorte deteccion " . nombreImg . ": el .ini no cuadra (apendido o truncado); regenero")
        FileDelete, %det%
        FileDelete, %info%
        if (!GenerarRecorte(img, det, info))
            return {ok: false}
        if (!LeerDesfaseRecorte(info, sdx, sdy)) {
            Log("Recorte deteccion " . nombreImg . ": el .ini sigue sin cuadrar tras regenerar")
            return {ok: false}
        }
    }
    w := 0
    h := 0
    TamanoImagen(img, w, h)
    dw := 0
    dh := 0
    TamanoImagen(det, dw, dh)
    if (w = 0 || dw = 0) {
        Log("Recorte deteccion " . nombreImg . ": no pude leer los tamanos (imagen o recorte ilegible)")
        return {ok: false}
    }
    return {ok: true, img: img, det: det, dx: sdx + 0, dy: sdy + 0, w: w, h: h, dw: dw, dh: dh}
}

; Lee el desfase (dx, dy) del .ini del recorte y dice si es COHERENTE.
; Un .ini sano tiene EXACTAMENTE dos lineas, un entero en cada una (mas,
; a lo sumo, el resto vacio del salto final). Si trae una tercera linea
; con contenido es que se apendio sobre uno viejo, y entonces las dos
; primeras son el desfase ANTIGUO acompanando a un recorte nuevo: hay
; que regenerar, no leerlo. Antes se tomaban las dos primeras lineas sin
; mirar nada mas y el desfase erroneo se quedaba fijado para siempre.
LeerDesfaseRecorte(info, ByRef dx, ByRef dy) {
    dx := 0
    dy := 0
    if (!FileExist(info))
        return false
    FileRead, txt, %info%
    partes := StrSplit(txt, "`n", "`r")
    a := partes[1]
    b := partes[2]
    if a is not integer
        return false
    if b is not integer
        return false
    if (partes.Length() > 3 || partes[3] != "")
        return false
    dx := a + 0
    dy := b + 0
    return true
}

; Genera el recorte de deteccion: recorta la imagen desde su primer pixel
; DISTINTIVO (ver PrimerPixelAncla en lib\gdi.ahk) y guarda el desfase
; (dx, dy) en el .ini asociado, una linea cada uno y en ese orden.
; Todo con GDI+ nativo: sin PowerShell y sin los ~230 ms de arranque
; que costaba lanzar el proceso.
GenerarRecorte(imgIn, imgOut, infoOut) {
    IniciarGdiPlus()
    w := 0
    h := 0
    TamanoImagen(imgIn, w, h)
    if (w < 1 || h < 1) {
        Log("GenerarRecorte: no pude leer el tamano de " . imgIn)
        return false
    }
    fx := 0
    fy := 0
    ; Valvula de escape: <imagen>_ancla.ini fija el ancla a mano cuando la
    ; heuristica de PrimerPixelAncla no sirve para esa plantilla concreta
    ; (por ejemplo si se recaptura una imagen y el unico color abundante
    ; que le queda pertenece a un elemento que cambia entre retos). Sin
    ; fichero no cambia nada: es opcional y no se versiona ninguno.
    ;   [ancla]
    ;   x=16
    ;   y=6
    SplitPath, imgIn, , dirIn, , baseIn
    anclaIni := dirIn . "\" . baseIn . "_ancla.ini"
    ax := ""
    ay := ""
    if (FileExist(anclaIni)) {
        IniRead, ax, %anclaIni%, ancla, x, ERROR
        IniRead, ay, %anclaIni%, ancla, y, ERROR
    }
    usaManual := false
    ; con el operador de tipo, no comparando contra la cadena "ERROR"
    if ax is integer
        if ay is integer
            usaManual := (ax >= 0 && ay >= 0)
    if (usaManual) {
        fx := ax + 0
        fy := ay + 0
        Log("GenerarRecorte: ancla manual " . fx . "," . fy . " (" . anclaIni . ")")
    } else if (!PrimerPixelAncla(imgIn, fx, fy)) {
        ; sin pixel distintivo: recorta desde la esquina (comportamiento previo)
        fx := 0
        fy := 0
    }
    if (fx < 0 || fx >= w || fy < 0 || fy >= h) {
        fx := 0
        fy := 0
    }
    cw := (w - fx < 160) ? (w - fx) : 160
    ch := (h - fy < 36) ? (h - fy) : 36
    ; El ancla se elige por COLOR, no por posicion, asi que puede caer pegada
    ; al borde derecho o inferior y dejar un recorte de unos pocos pixeles. Un
    ; recorte diminuto casa en decenas de sitios e ImageSearch devuelve el
    ; PRIMERO: el origen sale desplazado y no hay ningun error en el log.
    ; Con el criterio historico ("primer pixel con algun canal > 180") esto no
    ; podia pasar, porque en una captura de pantalla ese pixel cae siempre en
    ; las primeras filas; al exigir ahora que el color del ancla sea ABUNDANTE
    ; se saltan candidatos y el ancla SI puede irse al final de la imagen.
    ; Si el recorte sale degenerado se vuelve al de la esquina, que es lo que
    ; hacia el original cuando no encontraba ancla. Solo se hace si la esquina
    ; da de verdad mas: en una plantilla mas pequena que 32x12 no hay nada
    ; mejor que coger la imagen entera.
    if ((cw < 32 || ch < 12) && w >= 32 && h >= 12) {
        Log("GenerarRecorte: el ancla " . fx . "," . fy . " deja un recorte de " . cw . "x" . ch . " (demasiado pequeno para ser unico); recorto desde la esquina")
        fx := 0
        fy := 0
        cw := (w < 160) ? w : 160
        ch := (h < 36) ? h : 36
    }
    if (cw < 1 || ch < 1) {
        Log("GenerarRecorte: recorte de tamano invalido para " . imgIn)
        return false
    }
    if (!RecortarPNG(imgIn, imgOut, fx, fy, cw, ch)) {
        Log("GenerarRecorte: fallo el recorte PNG de " . imgIn)
        return false
    }
    ; FileOpen en modo "w" TRUNCA de verdad. El FileDelete + FileAppend que
    ; habia aqui APENDIA sobre el .ini viejo cuando el borrado fallaba
    ; (fichero en uso por un editor, por OneDrive o por tools\banco.ahk
    ; corriendo a la vez) y ErrorLevel salia 0 igualmente: quedaban cuatro
    ; lineas y se leian las dos VIEJAS junto al recorte nuevo.
    ; "UTF-8-RAW" = sin BOM; el .ini es ASCII puro y lo lee un FileRead.
    ; El `r`n va EXPLICITO: File.Write no traduce el `n suelto (ver la nota
    ; de lib\log.ahk), asi que escribir solo `n dejaba un .ini en LF donde el
    ; original (Set-Content de PowerShell) y el FileAppend que habia aqui
    ; ponian CRLF. LeerDesfaseRecorte se traga los dos, pero el fichero lo
    ; abre el usuario cuando reporta un fallo de deteccion y el repo entero
    ; es CRLF (.editorconfig, .gitattributes).
    f := FileOpen(infoOut, "w", "UTF-8-RAW")
    if (!IsObject(f)) {
        Log("GenerarRecorte: no pude escribir " . infoOut)
        return false
    }
    f.Write(fx . "`r`n" . fy . "`r`n")
    f.Close()
    return (FileExist(imgOut) && FileExist(infoOut))
}


; ============================================================
;  PANEL DE LOG Y CAPTURAS (politica U5)
; ============================================================

; Marca / consulta si el panel ya es invisible para las capturas.
; Si lo es, NUNCA hace falta esconderlo antes de un ImageSearch (se
; ahorran los 40 ms de Sleep en el camino caliente).
PanelExcluidoDeCaptura(marcar := -1) {
    static excluido := false
    if (marcar != -1)
        excluido := (marcar ? true : false)
    return excluido
}

; Intenta que el panel de log sea visible para el usuario pero INVISIBLE
; para BitBlt / ImageSearch (WDA_EXCLUDEFROMCAPTURE = 0x11). Exige
; Windows 10 2004+; si falla devuelve false y el llamador debe mover el
; panel fuera de la zona de busqueda (plan B obligatorio).
; El parametro es el hwnd del panel (Gui LogMsg).
OcultarPanelDeCaptura(hPanel) {
    global panelInvisibleParaCaptura
    PanelExcluidoDeCaptura(false)
    if (!panelInvisibleParaCaptura)
        return false
    if (!hPanel) {
        Log("Panel invisible para capturas: no hay ventana de panel todavia")
        return false
    }
    ok := DllCall("user32\SetWindowDisplayAffinity", "Ptr", hPanel, "UInt", 0x11, "Int")
    if (ok) {
        PanelExcluidoDeCaptura(true)
        Log("Panel excluido de las capturas (WDA_EXCLUDEFROMCAPTURE): ya no hay que esconderlo")
        return true
    }
    Log("SetWindowDisplayAffinity no disponible (necesita Windows 10 2004+); escondere el panel cuando estorbe")
    return false
}

; Solapa el panel de log con la region de busqueda? Politica CONDICIONAL:
; solo se esconde el panel cuando de verdad tapa lo que se busca, porque
; esconderlo cuesta 40 ms y los detectores de retos corren en cada vuelta.
PanelSolapaRegion(x1, y1, x2, y2) {
    global hLogWin
    if (!hLogWin)
        return false
    if (PanelExcluidoDeCaptura())
        return false
    ; DetectHiddenWindows esta en Off (valor por defecto, nadie lo cambia en
    ; el proyecto): un panel ya escondido no se encuentra y no se toca.
    WinGetPos, lx, ly, lw, lh, ahk_id %hLogWin%
    if (lx = "" || lw = "" || lw < 1 || lh < 1)
        return false
    return (x1 < lx + lw && x2 > lx && y1 < ly + lh && y2 > ly)
}

; Solapa el TOOLTIP de estado con la region de busqueda?
; El tooltip NO es el panel: es otra ventana (clase tooltips_class32) y
; SetWindowDisplayAffinity sobre la Gui del panel no lo excluye de las
; capturas. Sin este chequeo, con el panel ya excluido nada esconderia
; nunca el tooltip y taparlo sobre el boton daria falsos negativos (el
; BuscarBoton original lo borraba en TODAS las pasadas).
; Al ocultarse con `ToolTip` sin parametros deja de ser visible y
; WinGetPos (DetectHiddenWindows Off) ya no lo encuentra.
ToolTipSolapaRegion(x1, y1, x2, y2) {
    static pid := 0
    if (!pid)
        pid := DllCall("GetCurrentProcessId", "UInt")
    WinGetPos, tx, ty, tw, th, ahk_class tooltips_class32 ahk_pid %pid%
    if (tx = "" || tw = "" || tw < 1 || th < 1)
        return false
    return (x1 < tx + tw && x2 > tx && y1 < ty + th && y2 > ty)
}


; ============================================================
;  BUSQUEDA UNIFICADA
; ============================================================

; Un ImageSearch sobre una region, con la politica de ocultado del panel
; y (opcionalmente) un reintento unico con mas tolerancia.
; Devuelve {err, x, y, ms}:
;   err 0 = encontrado | 1 = no esta | 2 = la busqueda fallo
;   (region invalida o imagen ilegible; NUNCA se trata como "no esta")
; ocultarPanel = false significa "no toques la interfaz" (ni panel ni
; tooltip); lo usan los tests, que corren sin panel de log.
EjecutarBusqueda(det, tol, x1, y1, x2, y2, ocultarPanel := true, reintentoTol := 0) {
    if (det = "" || !FileExist(det))
        return {err: 2, x: 0, y: 0, ms: 0}
    if (x2 - x1 < 1 || y2 - y1 < 1)
        return {err: 2, x: 0, y: 0, ms: 0}
    if (tol = "")
        tol := 0
    oculto := false
    if (ocultarPanel) {
        ; politica CONDICIONAL: solo se aparta lo que de verdad tapa la
        ; region, y el Sleep de repintado se paga UNA vez como mucho.
        tapaPanel := PanelSolapaRegion(x1, y1, x2, y2)
        tapaTip   := ToolTipSolapaRegion(x1, y1, x2, y2)
        if (tapaPanel) {
            Gui, LogMsg:Hide
            oculto := true
        }
        if (tapaTip)
            ToolTip
        if (tapaPanel || tapaTip)
            Sleep, 40
    }
    t := A_TickCount
    ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol% %det%
    err := ErrorLevel
    if (err = 1 && reintentoTol > 0) {
        tol2 := tol + reintentoTol
        ImageSearch, fx, fy, %x1%, %y1%, %x2%, %y2%, *%tol2% %det%
        err := ErrorLevel
    }
    ms := A_TickCount - t
    if (oculto)
        Gui, LogMsg:Show, NoActivate
    return {err: err, x: fx, y: fy, ms: ms}
}

; Etiqueta para los logs: el nombre base de la imagen de referencia
; (suiza_btn, penalti, prueba_bandera...) si el llamador no da una.
EtiquetaRef(ref) {
    if (!IsObject(ref))
        return "Plantilla"
    ruta := ref.img
    if (ruta = "")
        return "Plantilla"
    SplitPath, ruta, , , , base
    return (base = "") ? "Plantilla" : base
}

; ------------------------------------------------------------
;  DetectarPlantilla: el UNICO "cache -> escaneo -> actualizar cache"
;
;  ref   : objeto de PrepararRecorte()
;  cache : objeto {x, y} con la ultima posicion conocida de la imagen
;          COMPLETA (campos vacios si no hay). Se ACTUALIZA IN SITU al
;          encontrarla (en v1 los objetos van por referencia, sin ByRef).
;          Solo se usa si x e y son ENTEROS: cualquier otra cosa (blanco,
;          "ERROR" de un IniRead) equivale a no tener cache.
;  opt   : {tol, margen, rect, permitirEscaneo, reintentoTol,
;           ocultarPanel, etiqueta, hwnd}
;          rect = {x1,y1,x2,y2} se INYECTA; asi la deteccion se puede
;          probar sin navegador. Si no viene, se deriva de opt.hwnd
;          (RectEdge, aunque el hwnd sea 0: entonces sale region vacia y
;          err 2, que es lo correcto) y, SOLO si no hay ni rect ni la
;          clave hwnd, del escritorio virtual entero (cientos de ms).
;          permitirEscaneo = false -> si el chequeo cacheado falla NO se
;          hace el escaneo completo (gate P1: el escaneo costo ~450 ms
;          en la sesion medida y acerto 0 de 262 veces, mientras el
;          chequeo cacheado cazo los 6 retos en 0 ms).
;
;  Devuelve {ok, x, y, via, err} con via = "cache" | "escaneo" | "".
;  err arrastra SIEMPRE el ErrorLevel real del ultimo ImageSearch: un 2
;  (region invalida / imagen ilegible) nunca se degrada a 1 ("no esta").
; ------------------------------------------------------------
DetectarPlantilla(ref, cache, opt) {
    if (!IsObject(opt))
        opt := {}
    if (!IsObject(ref) || !ref.ok)
        return {ok: false, x: 0, y: 0, via: "", err: 2}
    tol      := (opt.tol = "") ? 50 : opt.tol
    margen   := (opt.margen = "") ? 60 : opt.margen
    permitir := (opt.permitirEscaneo = "") ? true : opt.permitirEscaneo
    reintTol := (opt.reintentoTol = "") ? 0 : opt.reintentoTol
    ocultar  := (opt.ocultarPanel = "") ? true : opt.ocultarPanel
    etq      := (opt.etiqueta = "") ? EtiquetaRef(ref) : opt.etiqueta
    det      := ref.det
    errUlt   := 1   ; el err que se devuelve si no se llega a encontrar nada

    ; --- 1) chequeo instantaneo en la mini-region cacheada ---
    ; El cache puede traer basura ("ERROR" de un IniRead sin clave): sin
    ; validarlo, la aritmetica de AHK v1 da blanco, la mini-region acaba
    ; pegada al origen y se buscaria en el sitio equivocado en cada vuelta,
    ; en silencio. Solo un entero es una coordenada.
    cx := IsObject(cache) ? cache.x : ""
    cy := IsObject(cache) ? cache.y : ""
    if cx is not integer
        cx := ""
    if cy is not integer
        cy := ""
    if (cx != "" && cy != "") {
        ex := cx + ref.dx
        ey := cy + ref.dy
        cx1 := ex - margen
        cy1 := ey - margen
        cx2 := ex + ref.dw + margen
        cy2 := ey + ref.dh + margen
        AcotarAEscritorio(cx1, cy1, cx2, cy2)
        rc := EjecutarBusqueda(det, tol, cx1, cy1, cx2, cy2, ocultar, 0)
        if (rc.err = 0) {
            cache.x := rc.x - ref.dx
            cache.y := rc.y - ref.dy
            Log(etq . " busqueda rapida: OK (" . rc.ms . " ms)")
            return {ok: true, x: cache.x, y: cache.y, via: "cache", err: 0}
        }
        errUlt := rc.err
        if (rc.err = 2)
            Log(etq . " busqueda rapida: ERROR de busqueda (region " . cx1 . "," . cy1 . "," . cx2 . "," . cy2 . " o imagen ilegible)")
        else
            Log(etq . " busqueda rapida: fallo (" . rc.ms . " ms)", "debug")
    }

    ; --- 2) gate: sin permiso de escaneo, aqui se acaba (hallazgo P1) ---
    ; Se propaga el err de la mini-region: si fue 2 (region invalida) el
    ; llamador NO puede leerlo como "no esta", que es justo lo que pedia A1.
    if (!permitir) {
        Log(etq . ": no esta en la mini-region y el escaneo completo esta desactivado", "debug")
        return {ok: false, x: 0, y: 0, via: "", err: errUlt}
    }

    ; --- 3) escaneo completo de la region inyectada ---
    sx1 := 0
    sy1 := 0
    sx2 := 0
    sy2 := 0
    rect := opt.rect
    if (IsObject(rect)) {
        sx1 := rect.x1
        sy1 := rect.y1
        sx2 := rect.x2
        sy2 := rect.y2
    } else if (opt.HasKey("hwnd") && opt.hwnd != "") {
        ; HasKey y no "if (opt.hwnd)": con la ventana perdida el llamador
        ; pasa hwnd 0, y tratarlo como "no me han dado hwnd" lanzaria un
        ; escaneo del escritorio ENTERO (cientos de ms) en cada vuelta, capaz
        ; ademas de encontrar la plantilla en otra ventana cualquiera.
        ; Con RectEdge sale region vacia -> err 2, que es la verdad.
        RectEdge(opt.hwnd, sx1, sy1, sx2, sy2)
    } else {
        RectEscritorio(sx1, sy1, sx2, sy2)
    }
    AcotarAEscritorio(sx1, sy1, sx2, sy2)
    rs := EjecutarBusqueda(det, tol, sx1, sy1, sx2, sy2, ocultar, reintTol)
    if (rs.err = 0) {
        px := rs.x - ref.dx
        py := rs.y - ref.dy
        if (IsObject(cache)) {
            cache.x := px
            cache.y := py
        }
        Log(etq . " escaneo: OK (" . rs.ms . " ms)")
        return {ok: true, x: px, y: py, via: "escaneo", err: 0}
    }
    if (rs.err = 2)
        Log(etq . " escaneo: ERROR de busqueda (region " . sx1 . "," . sy1 . "," . sx2 . "," . sy2 . " o imagen ilegible)")
    else
        Log(etq . " escaneo: no esta (" . rs.ms . " ms)", "debug")
    return {ok: false, x: 0, y: 0, via: "", err: rs.err}
}

; Busqueda instantanea del RECORTE alrededor de la ultima posicion
; conocida (x, y) de la imagen completa. Envoltorio fino: nunca escanea
; la ventana entera. Devuelve {ok, x, y} de la imagen completa.
BuscarRapido(ref, tol, x, y) {
    cache := {x: x, y: y}
    res := DetectarPlantilla(ref, cache, {tol: tol, margen: 60, permitirEscaneo: false, ocultarPanel: true, etiqueta: "Boton"})
    if (!res.ok)
        return {ok: false}
    return {ok: true, x: res.x, y: res.y}
}

; Escaneo del RECORTE en toda la ventana de Edge (milisegundos gracias al
; anclaje en el pixel distintivo), con reintento unico a mas tolerancia.
; Envoltorio fino. Devuelve {ok, x, y} de la imagen completa.
BuscarBoton(ref, tol, edgeHwnd) {
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    cache := {x: "", y: ""}
    opt := {tol: tol, margen: 60, rect: {x1: x1, y1: y1, x2: x2, y2: y2}
          , permitirEscaneo: true, reintentoTol: 40, ocultarPanel: true, etiqueta: "Boton"}
    res := DetectarPlantilla(ref, cache, opt)
    if (!res.ok)
        return {ok: false}
    return {ok: true, x: res.x, y: res.y}
}
