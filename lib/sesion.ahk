; ============================================================
;  Ventanas de Edge y renovacion de la sesion InPrivate
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
; ============================================================

; Detecta la pantalla de verificacion humana de Cloudflare por el titulo
; de la ventana ("Just a moment..." / "Un momento" / mencion a Cloudflare).
; Solo DETECTA para pausar y avisar; el bot no resuelve el CAPTCHA.
; Si el hwnd ya NO existe devuelve false de forma explicita: una ventana
; muerta no es "no hay reto". Quien llama debe distinguir los dos casos
; con AsegurarVentanaEdge() antes de sacar conclusiones.
RetoHumano(hwnd) {
    if (hwnd = 0 || !WinExist("ahk_id " . hwnd))
        return false
    WinGetTitle, t, ahk_id %hwnd%
    if (t = "")
        return false
    if (InStr(t, "moment") || InStr(t, "Cloudflare") || InStr(t, "verify") || InStr(t, "verif") || InStr(t, "robot") || InStr(t, "attention required"))
        return true
    return false
}

; Activa la ventana de Edge SOLO si no esta ya activa (max 0.5 seg).
; Se llama en cada vuelta del bucle, asi que loguea en nivel "debug".
ActivarEdge(hwnd) {
    if (hwnd = 0 || !WinExist("ahk_id " . hwnd)) {
        Log("Activar Edge: la ventana " . hwnd . " ya no existe", "debug")
        return false
    }
    WinGet, active, ID, A
    if (active = hwnd)
        return true
    t := A_TickCount
    WinActivate, ahk_id %hwnd%
    WinWaitActive, ahk_id %hwnd%, , 0.5
    ok := (ErrorLevel = 0)
    Log("Activar Edge: " . (ok ? "OK" : "sin confirmar") . " (" . (A_TickCount - t) . " ms)", "debug")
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
            if (title = "")
                continue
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

; ------------------------------------------------------------
;  Censo de ventanas AJENAS (las que el bot no abrio)
; ------------------------------------------------------------
; El titulo NO distingue "la InPrivate que abri yo" de "una InPrivate que
; el usuario ya tenia abierta" (su correo, p.ej.): las dos llevan la marca
; "[InPrivate]". Confiar en el titulo tiene dos consecuencias reales:
;   1) el sondeo de ResetSesion empieza a los 250 ms, cuando Edge todavia
;      no ha creado NUESTRA ventana, asi que la unica con "InPrivate" en el
;      titulo es la del usuario y esa gana la carrera: acaba maximizada,
;      activada, sin boton que encontrar y CERRADA en el reinicio siguiente;
;   2) los reenganches (AsegurarVentanaEdge / RecuperarVentanaEdge) la
;      marcarian esInPrivate := true, que es el permiso para cerrarla.
; El criterio fiable es TEMPORAL, no de titulo: se censan todas las
; ventanas de Edge vivas justo ANTES del Run. La que el Run va a crear no
; puede estar en ese censo; cualquier hwnd que si este es del usuario y no
; se engancha ni se cierra jamas.
; Se censa en DOS momentos, los dos con la propiedad de "todo lo que ya vive
; es del usuario": antes de cada Run de ResetSesion, y una sola vez en la
; primera vuelta del bucle principal (AsegurarVentanaEdge), que es la unica
; proteccion del arranque que REUTILIZA una InPrivate del juego y por tanto
; nunca pasa por ResetSesion.
; El censo vive en un static (no hace falta una super-global nueva) y se
; REHACE entero en cada reinicio en vez de acumularse: Windows recicla los
; hwnd y una entrada vieja podria tapar una ventana nuestra futura.
VentanasAjenas(nuevo := "", asignar := false) {
    static censo := ""
    if (asignar)
        censo := nuevo
    return censo
}

; Censa las ventanas de Edge vivas AHORA MISMO. Llamar siempre justo antes
; de lanzar la ventana nueva, y pasarle en 'excluir' la nuestra que se
; acaba de cerrar: si el WinClose no llego a completarse, marcarla como
; ajena la haria intocable para siempre (no se volveria a cerrar nunca).
; OJO: 'excluir' es SOLO para eso. Una ventana previa que NO estamos
; cerrando tiene que entrar en el censo aunque sea la que el bot estaba
; usando, porque puede ser perfectamente del usuario (ver ResetSesion).
; No toca ErrorLevel: WinGet ,,List no lo modifica (comprobado ejecutandolo)
; y Log() se lo guarda y lo restaura.
CensarVentanasEdge(excluir := 0) {
    censo := {}
    cuantas := 0
    WinGet, listaAjenas, List, ahk_exe msedge.exe
    Loop, %listaAjenas% {
        h := listaAjenas%A_Index%
        if (h = excluir)
            continue
        censo[h . ""] := true
        cuantas++
    }
    VentanasAjenas(censo, true)
    Log("Censo de ventanas de Edge del usuario: " . cuantas . " (no se enganchan ni se cierran)", "debug")
    return censo
}

; true si 'hwnd' ya existia antes de que lanzaramos la nuestra.
; Mientras no se haya censado nada devuelve false: se conserva el
; comportamiento de antes en vez de bloquear reenganches.
EsVentanaAjena(hwnd) {
    censo := VentanasAjenas()
    if (hwnd = 0 || !IsObject(censo))
        return false
    return censo.HasKey(hwnd . "")
}

; Como EncontrarEdge pero SOLO para ventanas InPrivate y excluyendo dos
; hwnd (la vieja InPrivate y la normal original).
; B4: se DESCARTA siempre la ventana cuyo titulo no lleve "InPrivate" /
; "InPrivad", ANTES de mirar los terminos del juego. Motivo: el sondeo va
; cada 250 ms y la ventana NORMAL del usuario ya existe y ya tiene el
; titulo del juego en el primer sondeo, mientras la InPrivate recien
; lanzada aun no ha pintado el suyo; sin este filtro la ventana
; equivocada gana la carrera y acaba maximizada y activada.
; Los terminos del juego solo ORDENAN la preferencia: durante el reto de
; Cloudflare la pestana se titula "Just a moment..." y no contiene ningun
; termino del juego, pero SIEMPRE lleva "[InPrivate]".
; Ademas del filtro por titulo se descartan las ventanas CENSADAS antes del
; Run: una InPrivate del propio usuario tambien lleva la marca y, como el
; sondeo empieza mucho antes de que Edge pinte la nuestra, seria la unica
; candidata y ganaria la carrera (ver VentanasAjenas).
BuscarVentanaJuego(excl1, excl2) {
    WinGet, edgeList, List, ahk_exe msedge.exe
    busquedas := ["Mundial", "mucho.click", "mucho", "Clicks", "InPrivate", "InPrivad"]
    For i, termino in busquedas {
        Loop, %edgeList% {
            hwnd := edgeList%A_Index%
            if (hwnd = excl1 || hwnd = excl2)
                continue
            if (EsVentanaAjena(hwnd))
                continue   ; ya existia antes de nuestro Run: es del usuario
            WinGetTitle, title, ahk_id %hwnd%
            if (title = "")
                continue
            if (!InStr(title, "InPrivate") && !InStr(title, "InPrivad"))
                continue   ; ventana normal del usuario: NUNCA se engancha
            if InStr(title, termino)
                return hwnd
        }
    }
    return 0
}

; Garantiza que 'edgeHwnd' apunta a una ventana VIVA. Si la ventana murio
; (reinicio fallido, usuario que la cerro, Edge que se colgo) reengancha
; con EncontrarEdge(): sin esto WinGetPos devuelve vacio, RectEdge da
; 0,0,0,0 y TODOS los ImageSearch fallan para siempre.
; Devuelve true si hay ventana usable. La llama el bucle principal.
AsegurarVentanaEdge() {
    global edgeHwnd, esInPrivate
    static sinVentana := 0   ; vueltas seguidas sin ninguna ventana de Edge
    if (edgeHwnd != 0 && WinExist("ahk_id " . edgeHwnd)) {
        ; Censo INICIAL, una sola vez. ResetSesion censa antes de cada Run,
        ; pero en el arranque que REUTILIZA una InPrivate del juego no llega a
        ; llamarse nunca, asi que hasta el primer reinicio real las demas
        ; ventanas del usuario quedaban sin proteger frente al reenganche de
        ; mas abajo. Este es el momento seguro para hacerlo: la unica ventana
        ; NUESTRA es edgeHwnd y esta viva, luego cualquier otra que ya exista
        ; es del usuario. (Es la primera llamada del bucle principal, antes de
        ; que se pueda reenganchar nada.)
        if (!IsObject(VentanasAjenas()))
            CensarVentanasEdge(edgeHwnd)
        sinVentana := 0
        return true
    }
    nuevo := EncontrarEdge()
    if (nuevo = 0) {
        ; ATASCO: aqui el bot no hace NADA (quien llama duerme 1,5 s y
        ; vuelve). Con el unico aviso en nivel "debug" y nivelLog=info (el
        ; defecto) el panel no lo pintaba y el rotulo de fase seguia diciendo
        ; "Votando por ..." con el bot parado desde hacia minutos. La fase y
        ; el panel se publican SIEMPRE (no se repiten, son un estado); el log
        ; lo cuenta en "info" la primera vez y luego cada 20 vueltas (~30 s),
        ; que avisa sin inundar el fichero.
        sinVentana++
        Fase("Sin ventana de Edge - esperando")
        PanelEstado("*** NO HAY NINGUNA VENTANA DE EDGE ***"
            . "`nEl bot esta PARADO: no clickea a ciegas."
            . "`nAbre mucho.click en Edge y reenganchara solo."
            . "`nESC salir | F9 pausa")
        nivelAviso := (sinVentana = 1 || Mod(sinVentana, 20) = 0) ? "info" : "debug"
        Log("No hay ninguna ventana de Edge viva; espero sin clickear (x" . sinVentana . ")", nivelAviso)
        return false
    }
    sinVentana := 0
    WinGetTitle, t, ahk_id %nuevo%
    edgeHwnd := nuevo
    ; La ventana reenganchada puede ser la NORMAL del usuario: marcar
    ; esInPrivate := false evita que un reinicio posterior se la cierre.
    ; Y puede ser tambien una InPrivate SUYA, que por titulo es igual que la
    ; nuestra: ahi manda el censo previo al Run (ver VentanasAjenas). Una
    ; ventana que ya existia no es nuestra, asi que no se marca InPrivate y
    ; ningun reinicio se la cerrara.
    ajena := EsVentanaAjena(nuevo)
    esInPrivate := (!ajena && (InStr(t, "InPrivate") || InStr(t, "InPrivad"))) ? true : false
    Log("La ventana de Edge se perdio; reengancho a hwnd " . nuevo . " ('" . SubStr(t, 1, 40) . "'), InPrivate=" . (esInPrivate ? "si" : "no") . (ajena ? " (ventana del usuario: no se cerrara)" : ""))
    MarcarBotonPerdido("cambio la ventana de Edge")
    return true
}

; Lee la URL de la barra de direcciones de Edge (Ctrl+L, Ctrl+C).
; Restaura el portapapeles. Devuelve "" si no obtuvo una URL http.
CapturarURL(hwnd) {
    if (hwnd = 0 || !WinExist("ahk_id " . hwnd)) {
        Log("No pude leer la URL: la ventana " . hwnd . " ya no existe")
        return ""
    }
    ; Sin foco CONFIRMADO no se envia nada: ^l / ^c irian a la ventana que
    ; estuviera activa (otra aplicacion del usuario) y ademas devolverian
    ; una URL falsa. Quien llama ya trata "" como "usa la URL por defecto".
    if (!ActivarEdge(hwnd)) {
        Log("No pude leer la URL: no consegui activar la ventana de Edge " . hwnd)
        return ""
    }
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

; Marca que ya no se puede confiar en la posicion del boton.
; En modo MANUAL la imagen no casa nunca por diseno: poner
; botonUbicado := false dejaria el bot colgado para siempre repitiendo
; "Boton aun no ubicado". Por eso en manual se CONSERVA la posicion y se
; avisa de que hay que verificarla a ojo (F8 vuelve a marcarla).
MarcarBotonPerdido(motivo) {
    global modoManual, botonUbicado, btnX, btnY
    global cropPrevListo, hashPrev
    ; En los TRES caminos que llegan aqui (ventana reenganchada, reinicio
    ; fallido, boton no reaparecido) la pantalla ya no es la de antes: el
    ; recorte-baseline del detector de congelamiento y el hash de actividad
    ; se tomaron sobre otra ventana. Compararlos daria un veredicto
    ; inventado justo cuando mas importa acertar, asi que se invalidan aqui,
    ; en el unico sitio comun. (Se invalidan tambien en modo manual: que la
    ; posicion del boton se conserve no hace validos los del contador.)
    cropPrevListo := false
    hashPrev := -1
    if (modoManual) {
        botonUbicado := true
        Log("Modo manual: conservo la posicion marcada (" . btnX . "," . btnY . ") aunque " . motivo . ". Verifica a ojo que el boton sigue ahi; F8 lo vuelve a marcar.")
        return
    }
    botonUbicado := false
    Log("Boton sin ubicar: " . motivo)
}

; Reinicia la sesion y vuelve a localizar el boton. Reintenta mientras
; la pagina InPrivate termina de cargar/renderizar (hasta ~12 s), y
; resuelve pruebas si aparecen. Solo si tras todo eso no aparece, avisa.
; Los retos devuelven 0 = no habia | 1 = resuelto | 2 = habia pero se
; agoto el tope: un 2 NO cuenta como reto resuelto.
ReiniciarSesionCompleta() {
    global edgeHwnd, esInPrivate, gameURL, refBtn, tolBoton, modoManual, modoImagen
    global btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2, posFile, imgBoton, botonUbicado
    Fase("Renovando sesion (InPrivate limpia)")
    if (!ResetSesion(edgeHwnd, esInPrivate, gameURL)) {
        MarcarBotonPerdido("el reinicio de sesion fallo y no hay ventana de Edge usable")
        return false
    }
    ; En modo manual (o sin imagen de referencia) buscar por ImageSearch no
    ; tiene sentido: se conserva la posicion marcada a mano.
    if (modoManual || !modoImagen || !IsObject(refBtn) || !refBtn.ok) {
        botonUbicado := true
        Log("Sesion renovada; " . (modoManual ? "modo manual" : "sin imagen de referencia") . ": conservo la posicion (" . btnX . "," . btnY . "). Verifica a ojo que el boton sigue ahi; F8 lo vuelve a marcar.")
        return true
    }
    Log("Buscando el boton en la sesion nueva...")
    r := {ok: false}
    Loop, 12 {   ; ~12 intentos con espera: cubre carga + render
        vuelta := A_Index
        ActivarEdge(edgeHwnd)
        r := BuscarBoton(refBtn, tolBoton, edgeHwnd)
        if (r.ok)
            break
        ; puede haber prueba (penalti/bandera) o cookies/carga en curso
        codPen := ManejarPenalti(edgeHwnd)
        codBan := (codPen = 0) ? ManejarPruebaBandera(edgeHwnd) : 0
        if (codPen = 1 || codBan = 1) {
            r := BuscarBoton(refBtn, tolBoton, edgeHwnd)
            if (r.ok)
                break
        } else if (codPen = 2 || codBan = 2) {
            Log("Reto presente pero sin resolver (tope agotado) durante el reinicio", "debug")
        }
        Log("Vuelta " . vuelta . "/12: el boton aun no aparece tras el reinicio", "debug")
        Sleep, 1000
    }
    if (r.ok) {
        btnX := r.x
        btnY := r.y
        CalcularZona(btnX, btnY, btnAncho, btnAlto, zx1, zy1, zx2, zy2)
        GuardarPos(posFile, btnX, btnY, imgBoton)
        botonUbicado := true
        Log("Boton relocalizado tras reinicio en " . btnX . "," . btnY)
        return true
    }
    MarcarBotonPerdido("no aparecio tras el reinicio (la pagina no cargo o hay verificacion de Cloudflare). No clickeo a ciegas")
    return false
}

; Reengancha a cualquier ventana de Edge viva cuando el reinicio se
; queda a medias. Sin esto edgeHwnd apuntaria a la ventana YA CERRADA y
; el bot se colgaria para siempre ("Boton aun no ubicado" en bucle).
; NO toca nada si la ventana que ya teniamos sigue VIVA: el reinicio
; tambien puede fallar sin haber cerrado ninguna ventana (cuando no
; estabamos en InPrivate no se cierra nada), y ahi cambiar de hwnd
; desincronizaria hOut del esInPrivate de quien llama -- el arranque
; pasa una variable temporal como privOut y descarta su valor si el
; reinicio fallo, asi que el global esInPrivate se quedaria en true
; apuntando a otra ventana, y el siguiente reinicio le cerraria al
; usuario su ventana normal.
; privOut se deduce del TITULO mas el CENSO: solo se marca InPrivate la que
; lleva la marca Y no estaba viva antes de nuestro Run, de modo que ni la
; ventana normal del usuario ni una InPrivate suya se cierran jamas; y si lo
; que se recupera SI es una InPrivate nuestra, marcarla permite que el
; proximo reinicio la cierre y limpie de verdad la sesion.
RecuperarVentanaEdge(ByRef hOut, ByRef privOut) {
    if (hOut != 0 && WinExist("ahk_id " . hOut))
        return true
    hOut := EncontrarEdge()
    if (hOut = 0) {
        privOut := false
        Log("ERROR: no queda ninguna ventana de Edge; el bot no tiene donde trabajar")
        return false
    }
    WinGetTitle, t, ahk_id %hOut%
    ajena := EsVentanaAjena(hOut)
    privOut := (!ajena && (InStr(t, "InPrivate") || InStr(t, "InPrivad"))) ? true : false
    Log("Reenganchado a la ventana de Edge " . hOut . " ('" . SubStr(t, 1, 40) . "', InPrivate=" . (privOut ? "si" : "no") . (ajena ? ", ventana del usuario: NO se cerrara" : "") . "); OJO: la sesion NO quedo limpia")
    return true
}

; Reinicia la sesion abriendo una ventana InPrivate LIMPIA con el juego.
; Si ya estabamos en InPrivate, cierra esa ventana primero para terminar
; la sesion privada (y borrar sus cookies) antes de abrir la nueva.
; La ventana normal original del usuario NUNCA se cierra.
; Actualiza edgeHwnd y esInPrivate por referencia. Devuelve true SOLO si
; hay sesion nueva de verdad; si falla, deja edgeHwnd apuntando a una
; ventana viva (RecuperarVentanaEdge) pero devuelve false, para que el
; fallo se vea y se cuente en vez de darse por bueno.
ResetSesion(ByRef edgeHwnd, ByRef esInPrivate, url) {
    global esperaCargaReset, ventanaOriginal
    if (url = "") {
        Log("Reinicio abortado: no hay URL")
        return false
    }
    Log("=== REINICIO DE SESION (InPrivate) ===")
    oldHwnd := edgeHwnd
    ; ORDEN CRITICO - NO INVERTIR: Edge comparte UNA sola sesion InPrivate
    ; entre todas sus ventanas. Si se abriera la nueva antes de cerrar la
    ; vieja, la nueva se uniria a la misma sesion sucia y el reinicio no
    ; limpiaria nada. El precio es esta ventana de tiempo sin ventana viva,
    ; que se cubre con RecuperarVentanaEdge en los dos caminos de fallo.
    if (esInPrivate) {
        WinClose, ahk_id %oldHwnd%
        WinWaitClose, ahk_id %oldHwnd%, , 3
        Sleep, 700   ; dar tiempo a Edge a cerrar la sesion privada (borra cookies)
    }
    ; Censo JUSTO ANTES del Run (y despues del WinClose): a partir de aqui
    ; toda ventana de Edge ya viva es del usuario y queda fuera del sondeo de
    ; abajo y de los reenganches. Es lo unico que distingue "la InPrivate que
    ; abri yo" de "la InPrivate que el usuario ya tenia" (ver VentanasAjenas).
    ; Solo se excluye oldHwnd si la ACABAMOS de cerrar (esInPrivate). Si no la
    ; cerramos sigue viva y NO es nuestra: en el arranque es justo la ventana
    ; que encontro EncontrarEdge -- que puede ser una InPrivate cualquiera del
    ; usuario, su correo p.ej. --, y dejarla fuera del censo permitiria que un
    ; reenganche posterior la marcase esInPrivate := true y que el reinicio
    ; siguiente se la cerrase, que es exactamente el fallo que se corrige.
    CensarVentanasEdge(esInPrivate ? oldHwnd : 0)
    ; --start-maximized: que la ventana nueva tenga el MISMO tamano que la
    ; original, para que el layout responsive (y el boton) coincida con la
    ; imagen de referencia; si no, ImageSearch no lo encuentra por diferencia
    ; de escala. Captura las imagenes con la ventana MAXIMIZADA.
    ; --no-first-run: evita la pantalla de bienvenida en un perfil nuevo.
    Run, msedge.exe -inprivate --no-first-run --start-maximized "%url%",, UseErrorLevel, nuevoPid
    elRun := ErrorLevel
    if (elRun = "ERROR") {
        Log("ERROR: no pude lanzar 'msedge.exe -inprivate'; intento reenganchar a una ventana existente")
        RecuperarVentanaEdge(edgeHwnd, esInPrivate)
        ; false SIEMPRE: se reengancho un hwnd usable, pero la sesion NO se
        ; renovo. Devolver true aqui haria que quien llama diese por buena
        ; una pagina que nunca se recargo (y que no se contase el fallo).
        return false
    }
    ; esperar la NUEVA ventana del juego, excluyendo la vieja y la normal
    ; original (para no reactivar por error la ventana normal del usuario)
    nuevo := 0
    Loop, 80 {   ; hasta ~20 seg: en frio Edge + Cloudflare pasan de 10 s
        Sleep, 250
        h := BuscarVentanaJuego(oldHwnd, ventanaOriginal)
        if (h != 0) {
            nuevo := h
            break
        }
    }
    if (nuevo = 0) {
        ; No se acepta una InPrivate del usuario como sustituta: si Edge
        ; abrio el juego como PESTANA en la suya en vez de crear ventana,
        ; engancharla la maximizaria y el reinicio siguiente se la cerraria.
        Log("ERROR: no aparecio NINGUNA ventana InPrivate nueva tras el reinicio (selector de perfiles de Edge, o el juego se abrio como pestana en una InPrivate que ya era del usuario); intento reenganchar")
        RecuperarVentanaEdge(edgeHwnd, esInPrivate)
        return false   ; reenganchado pero SIN sesion nueva: es un fallo
    }
    edgeHwnd := nuevo
    esInPrivate := true
    WinMaximize, ahk_id %nuevo%   ; asegurar tamano identico a la captura
    ActivarEdge(edgeHwnd)
    Log("Sesion InPrivate nueva lista (hwnd " . nuevo . "); esperando carga...")
    Sleep, %esperaCargaReset%
    return true
}
