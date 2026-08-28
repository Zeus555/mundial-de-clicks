; ============================================================
;  Retos del juego: penalti y prueba de banderas
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
;
;  La deteccion va SIEMPRE por DetectarPlantilla() (lib\deteccion.ahk):
;  el patron "mini-region cacheada -> escaneo completo" vive alli y aqui
;  solo se decide si se permite el escaneo. Los clicks salen por Clic()
;  (lib del script principal) para que --dry-run no vote de verdad.
;
;  Los re-chequeos de "sigue el reto en pantalla?" no pueden usar
;  DetectarPlantilla (necesitan el codigo de error crudo, no un bool), pero
;  TAMPOCO usan ImageSearch a pelo: van por EjecutarBusqueda() del mismo
;  lib\deteccion.ahk, que es el unico sitio donde una region degenerada
;  (RectEdge devuelve 0,0,0,0 con Edge minimizado o cerrado) o una imagen
;  ilegible se distinguen como err 2 en vez de confundirse con "no esta".
;  Confundirlas daria el reto por superado sin haberlo tocado y, en la
;  prueba de banderas, aprenderia ademas un par equivocado.
; ============================================================

; Prueba del PENALTI:
; 1) Detecta la porteria con su RECORTE. El chequeo rapido en la mini-region
;    cacheada es gratis (0 ms) y caza el reto; el escaneo de ventana completa
;    costo ~450 ms de media en la sesion medida y acerto 0 de 130 veces
;    (130 son los escaneos de penalti; los 262 que citan click_suiza.ahk y
;    lib\deteccion.ahk son penalti 130 + quiz 132, la misma sesion), asi que
;    solo se hace si el llamador lo permite ('permitirEscaneo').
; 2) Si esta: click aleatorio (Random) en una de las TRES areas
;    (izquierda / centro donde el guante / derecha) hasta superarla.
; Devuelve: 0 = no habia reto | 1 = habia y lo resolvi
;           2 = habia y NO lo resolvi (tope de intentos agotado, o Edge dejo
;               de ser medible y se abandono para no clickear a ciegas)
ManejarPenalti(edgeHwnd, permitirEscaneo := true) {
    global penaltiRef, tolPenalti, tolPenaltiEscaneo, esperaPenalti, maxIntentosPenalti
    global penX, penY, posFile
    if (!IsObject(penaltiRef))
        return 0
    pw := penaltiRef.w
    ph := penaltiRef.h
    dw := penaltiRef.dw
    dh := penaltiRef.dh
    ddx := penaltiRef.dx
    ddy := penaltiRef.dy
    det := penaltiRef.det

    ; Tolerancia del PRIMER pase del escaneo de ventana completa (mas
    ; estricta = mas rapida). Ya NO es "la" tolerancia del escaneo: si queda
    ; por debajo de tolPenalti se reintenta con la de deteccion antes de
    ; rendirse. Bajarla sin ese reintento perdia el penalti en una instalacion
    ; nueva, donde penX/penY estan vacios y el escaneo completo es el UNICO
    ; camino para cazarlo la primera vez.
    ; Si no viene configurada cae en tolPenalti: un ImageSearch con "*" vacio
    ; devolveria ErrorLevel 2 en cada vuelta.
    tolFull := tolPenaltiEscaneo
    if tolFull is not number
        tolFull := tolPenalti

    ; --- 1) esta la prueba? primero la mini-region cacheada ---
    cache := {x: penX, y: penY}
    opt := {tol: tolPenalti, margen: 40, permitirEscaneo: false, etiqueta: "Penalti", hwnd: edgeHwnd}
    res := DetectarPlantilla(penaltiRef, cache, opt)
    ; --- 2) escaneo completo SOLO si el llamador lo permite. Va en una
    ;        llamada aparte (con cache 0, que salta la mini-region ya
    ;        probada) porque usa su propia tolerancia ---
    if (!res.ok && permitirEscaneo) {
        opt.tol := tolFull
        ; rapido primero, tolerante despues: recupera la sensibilidad del
        ; original (tolPenalti) sin renunciar al pase barato. EjecutarBusqueda
        ; solo reintenta cuando err = 1, asi que un err 2 llega intacto. Con
        ; tolPenaltiEscaneo >= tolPenalti el reintento vale 0 y no cuesta nada.
        opt.reintentoTol := (tolPenalti > tolFull) ? tolPenalti - tolFull : 0
        opt.permitirEscaneo := true
        res := DetectarPlantilla(penaltiRef, 0, opt)
    }
    if (!res.ok)
        return 0
    Fase("Reto: PENALTI")

    ; posicion de la porteria completa
    px := res.x
    py := res.y
    penX := px
    penY := py
    Log("PENALTI detectado en " . px . "," . py . " (via " . res.via . ")")
    IniWrite, %penX%, %posFile%, penalti, x
    IniWrite, %penY%, %posFile%, penalti, y

    ; --- 3) patear: click aleatorio entre las tres areas ---
    ; 'errSeguidos' cuenta las veces SEGUIDAS que no se pudo medir nada (Edge
    ; sin geometria o err 2 de busqueda). Solo se pone a 0 cuando una medicion
    ; es CONCLUYENTE, es decir cuando alguna de las dos busquedas de la vuelta
    ; localiza el card (err 0). Un err 1 de la mini-region no cuenta: no
    ; concluye nada por si solo, delega en la confirmacion de ventana completa.
    ; Sin este contador, un Edge minimizado o cerrado a media prueba se llevaba
    ; los 40 pateos enteros clickeando a ciegas sobre la ventana que ahora
    ; ocupe ese sitio.
    intentos := 0
    errSeguidos := 0
    While (intentos < maxIntentosPenalti) {
        EsperarSiPausado()
        ; Guardia PREVIA al clic (no despues): asi no sale ni un clic ciego.
        ; WinExist no basta, una ventana MINIMIZADA sigue existiendo; hay que
        ; exigir geometria utilizable, que es lo que RectEdge deja a 0,0,0,0.
        gx1 := 0
        gy1 := 0
        gx2 := 0
        gy2 := 0
        RectEdge(edgeHwnd, gx1, gy1, gx2, gy2)
        if (!WinExist("ahk_id " . edgeHwnd) || gx2 - gx1 < 1 || gy2 - gy1 < 1) {
            errSeguidos++
            if (errSeguidos >= 3) {
                Log("Penalti: Edge no es utilizable (cerrado o minimizado); abandono sin clickear a ciegas")
                return 2
            }
            Sleep, 500
            continue   ; sin intentos++: no consume tope, pero errSeguidos acota el bucle
        }
        intentos++
        Random, cual, 1, 3
        areaX := px + Round(pw * ((cual = 1) ? 0.17 : ((cual = 2) ? 0.50 : 0.83)))
        areaY := py + Round(ph * 0.55)
        Random, rx, -10, 10
        Random, ry, -10, 10
        Clic(areaX + rx, areaY + ry)
        Log("Penal #" . intentos . ": tiro " . ((cual = 1) ? "IZQUIERDA" : ((cual = 2) ? "CENTRO" : "DERECHA")))
        Sleep, %esperaPenalti%

        ; --- re-chequeo en la mini-region alrededor de la ultima posicion ---
        ; Por EjecutarBusqueda (lib\deteccion.ahk) y NO por un ImageSearch
        ; suelto: solo alli una region degenerada da err 2. Con ImageSearch
        ; a pelo, una region de tamano 0 (la que devuelve RectEdge cuando
        ; Edge esta minimizado o ya no existe) da ErrorLevel 1 = "no esta"
        ; y el penalti se daria por superado sin haberlo tocado.
        ex := px + ddx
        ey := py + ddy
        rx1 := ex - 40
        ry1 := ey - 40
        rx2 := ex + dw + 40
        ry2 := ey + dh + 40
        ; Acotar contra el ESCRITORIO VIRTUAL, no contra 0: con Edge en un
        ; monitor a la izquierda o arriba del primario las coordenadas son
        ; NEGATIVAS, y machacarlas a 0 deja x2 < x1, o sea err 2 en cada
        ; vuelta y el reto entero resuelto a ciegas.
        AcotarAEscritorio(rx1, ry1, rx2, ry2)
        rm := EjecutarBusqueda(det, tolPenalti, rx1, ry1, rx2, ry2)
        if (rm.err = 2) {
            ; region invalida o imagen ilegible: NO dar el penalti por superado.
            ; Puntual se tolera, PERSISTENTE no: si no se puede medir, seguir
            ; pateando 40 veces es exactamente clickear a ciegas.
            errSeguidos++
            if (errSeguidos >= 3) {
                Log("Penalti: 3 re-chequeos seguidos con ERROR de busqueda; abandono sin seguir pateando")
                return 2
            }
            Log("Penal #" . intentos . ": re-chequeo con ERROR de busqueda; sigo pateando")
            continue
        }
        if (rm.err = 0) {
            ; sigue ahi; el shake pudo moverlo -> refrescar posicion.
            ; Medicion CONCLUYENTE: aqui SI se reinicia el contador.
            errSeguidos := 0
            px := rm.x - ddx
            py := rm.y - ddy
            continue
        }

        ; err 1 (no esta en la mini-region). El shake desplaza el card,
        ; asi que +-40 px no basta para dar la prueba por superada: se
        ; CONFIRMA con un escaneo completo de la ventana.
        ; OJO: un err 1 aqui NO reinicia 'errSeguidos'. La vuelta todavia no
        ; ha medido nada concluyente -quien decide es la confirmacion de
        ; abajo-, y reiniciarlo en este punto dejaba el corte por
        ; 'confirmaciones seguidas con ERROR' en codigo MUERTO: el contador
        ; volvia a 0 en cada vuelta antes de llegar a el, asi que nunca
        ; pasaba de 1 y se pateaban las 40 veces sin poder comprobar nada.
        Sleep, 300
        ex1 := 0
        ey1 := 0
        ex2 := 0
        ey2 := 0
        RectEdge(edgeHwnd, ex1, ey1, ex2, ey2)
        ; Con tolPenalti, NO con tolFull: confirmar la AUSENCIA con la
        ; tolerancia mas estricta del script es pedirle mas al chequeo que
        ; decide "superado" que al que detecto el reto. A media animacion
        ; (shake, fundido) el card no casaria, err 1, y se daria el penalti
        ; por superado con la porteria todavia en pantalla. Equivocarse hacia
        ; "sigue ahi" es el lado seguro, y esto no esta en el camino caliente:
        ; solo corre despues de un pateo.
        rc := EjecutarBusqueda(det, tolPenalti, ex1, ey1, ex2, ey2)
        if (rc.err = 1) {
            Log("PENALTI superado tras " . intentos . " intento(s)")
            Sleep, 1000
            return 1
        }
        if (rc.err = 2) {
            ; busqueda fallida: no hay posicion fiable, px/py se quedan como estan
            errSeguidos++
            if (errSeguidos >= 3) {
                Log("Penalti: 3 confirmaciones seguidas con ERROR de busqueda; abandono sin seguir pateando")
                return 2
            }
            Log("Penal #" . intentos . ": confirmacion con ERROR de busqueda; sigo pateando")
            continue
        }
        errSeguidos := 0   ; la confirmacion respondio: medicion concluyente
        ; err 0: seguia presente, solo se movio fuera de la mini-region
        px := rc.x - ddx
        py := rc.y - ddy
        Log("Penal #" . intentos . ": el card se movio a " . px . "," . py, "debug")
    }
    Log("Penalti: tope de " . maxIntentosPenalti . " intentos alcanzado (reto SIN resolver)")
    return 2
}

; Prueba "QUE SELECCION ES": detecta el reto y, si RECONOCE el pais pedido
; (por una linea aprendida), clickea su bandera directo. Si no lo reconoce,
; lo resuelve por recorrido secuencial (un clic errado solo hace shake, no
; re-baraja) y APRENDE el par (imagen de la linea <-> bandera correcta) para
; reconocerlo la proxima vez. Tras unos cuantos retos distintos, siempre 1 clic.
; Devuelve: 0 = no habia reto | 1 = habia y lo resolvi
;           2 = habia y NO lo resolvi (tope de intentos agotado, o Edge dejo
;               de ser medible y se abandono para no clickear a ciegas)
ManejarPruebaBandera(edgeHwnd, permitirEscaneo := true) {
    global quizRef, tolBandera, tolNombre, esperaBandera, maxIntentosBandera
    global quizX, quizY, posFile, aprendidas, dirApre
    if (!IsObject(quizRef))
        return 0
    det := quizRef.det

    ; --- esta la prueba? mini-region cacheada y, si se permite, escaneo ---
    cache := {x: quizX, y: quizY}
    opt := {tol: tolBandera, margen: 40, permitirEscaneo: permitirEscaneo, etiqueta: "Prueba de banderas", hwnd: edgeHwnd}
    res := DetectarPlantilla(quizRef, cache, opt)
    if (!res.ok)
        return 0
    Fase("Reto de banderas: que seleccion es?")

    ; posicion del card y geometria de los 3 slots
    hx := res.x
    hy := res.y
    quizX := hx
    quizY := hy
    Log("Prueba de banderas detectada en " . hx . "," . hy . " (via " . res.via . ")")
    IniWrite, %quizX%, %posFile%, quiz, x
    IniWrite, %quizY%, %posFile%, quiz, y
    posX1 := 0
    posX2 := 0
    posX3 := 0
    posY  := 0
    CalcularSlotsQuiz(hx, hy, posX1, posX2, posX3, posY)

    ; region de la linea "Toca la bandera de X" (clave de aprendizaje)
    lineaX1 := 0
    lineaY1 := 0
    lineaW  := 0
    lineaH  := 0
    CalcularLineaQuiz(hx, hy, lineaX1, lineaY1, lineaW, lineaH)
    ; Region de busqueda (algo mas amplia, tolera desplazamientos).
    ; Las dos regiones se acotan contra el ESCRITORIO VIRTUAL, no contra 0:
    ; con Edge en un monitor a la izquierda o arriba del primario las
    ; coordenadas son NEGATIVAS y forzarlas a 0 dejaria x2 < x1, es decir
    ; err 2 en cada busqueda de par aprendido.
    lsX1 := lineaX1 - 15
    lsY1 := lineaY1 - 15
    lsX2 := lineaX1 + lineaW + 15
    lsY2 := lineaY1 + lineaH + 15
    AcotarAEscritorio(lsX1, lsY1, lsX2, lsY2)
    ; region que abarca los 3 slots (donde buscar la bandera)
    slotsX1 := posX1 - 70
    slotsY1 := posY - 55
    slotsX2 := posX3 + 70
    slotsY2 := posY + 55
    AcotarAEscritorio(slotsX1, slotsY1, slotsX2, slotsY2)

    ; --- 1) reconozco el pais pedido? -> click DIRECTO a su bandera ---
    ; geoFiable: si tras el clic directo no se pudo leer la posicion del card,
    ; posX1..posX3 / la region de la linea son las de ANTES del shake y
    ; cualquier captura de aprendizaje saldria descuadrada.
    reconocido := false
    geoFiable := true
    For i, a in aprendidas {
        nomFile := a.nom
        rn := EjecutarBusqueda(nomFile, tolNombre, lsX1, lsY1, lsX2, lsY2)
        if (rn.err != 0) {
            if (rn.err = 2)
                Log("Aprendida #" . a.idx . ": ERROR de busqueda de su linea (fichero o region)", "debug")
            continue
        }
        reconocido := true
        Fase("Reto de banderas: RECONOCIDA (clic directo)")
        flagFile := a.flag
        falloPar := false
        rb := EjecutarBusqueda(flagFile, tolBandera, slotsX1, slotsY1, slotsX2, slotsY2)
        if (rb.err = 0) {
            Random, rx, -8, 8
            Random, ry, -8, 8
            Clic(rb.x + a.fw // 2 + rx, rb.y + a.fh // 2 + ry)
            Log("Reto RECONOCIDO (aprendida #" . a.idx . "): click directo en la bandera")
            Sleep, %esperaBandera%
            nfx := ""
            nfy := ""
            if (!RetoBanderaSigue(edgeHwnd, det, tolBandera, nfx, nfy)) {
                ; El par acerto: se le perdonan los tropiezos anteriores. Sin
                ; esto el contador era acumulativo de por vida del proceso y
                ; dos tropiezos transitorios separados por horas borraban del
                ; disco un par que funcionaba. 'a' es el objeto guardado (en
                ; v1 los objetos van por referencia), asi que esto persiste.
                a.fallos := 0
                Log("PRUEBA DE BANDERA superada (reconocida)")
                Sleep, 800
                return 1
            }
            ; el clic errado ya provoco el shake, asi que posX1..posX3/posY y
            ; la region de la linea son las de ANTES: refrescarlas o el par
            ; que se re-capture saldria descuadrado
            if (nfx != "") {
                hx := nfx - quizRef.dx
                hy := nfy - quizRef.dy
                CalcularSlotsQuiz(hx, hy, posX1, posX2, posX3, posY)
                CalcularLineaQuiz(hx, hy, lineaX1, lineaY1, lineaW, lineaH)
                Log("Reconocida pero no cerro; paso a recorrido secuencial")
                falloPar := true
            } else {
                ; err 2: sigue presente pero la busqueda NO se pudo ejecutar.
                ; La geometria se queda como estaba y no sirve para capturar
                ; un par nuevo; y NO cuenta como fallo del par (regla de la
                ; cabecera: un err 2 nunca se lee como "no esta").
                geoFiable := false
                Log("Reconocida y sin poder confirmar (ERROR de busqueda); no lo cuento como fallo del par")
            }
        } else if (rb.err = 2) {
            ; Misma regla: "no pude buscar" (PNG ilegible, region degenerada)
            ; no es "su bandera no aparece". Apuntarlo gastaria una de las dos
            ; vidas del par y acabaria borrando del disco un aprendizaje bueno.
            ; Comparar con el err 2 de la linea, mas arriba, que ya lo hace bien.
            Log("Aprendida #" . a.idx . ": ERROR de busqueda de su bandera; no lo cuento como fallo del par", "debug")
        } else {
            Log("Linea reconocida (#" . a.idx . ") pero su bandera no aparece; recorrido secuencial")
            falloPar := true
        }
        ; un par malo seria PERMANENTE: la guarda !reconocido impide volver a
        ; aprender ese pais. Al SEGUNDO fallo SEGUIDO (el acierto pone el
        ; contador a 0) se borra del disco y de la lista y se re-aprende en
        ; este mismo reto. Solo un err 1 -busque bien y NO estaba- es
        ; evidencia contra el par.
        if (falloPar) {
            a.fallos := a.fallos + 1
            if (a.fallos >= 2) {
                Log("Par aprendido #" . a.idx . " fallo 2 veces seguidas: lo borro para re-aprenderlo")
                FileDelete, % a.nom
                FileDelete, % a.flag
                aprendidas.RemoveAt(i)
                reconocido := false
            } else {
                Log("Par aprendido #" . a.idx . ": fallo " . a.fallos . "/2", "debug")
            }
        }
        break
    }

    ; --- 2) No reconocido: capturar la linea y las 3 banderas ANTES de
    ;        clickear, para poder aprender el par al acertar ---
    okCap := false
    tKey := ""
    tF1  := ""
    tF2  := ""
    tF3  := ""
    if (!reconocido && !geoFiable)
        Log("No aprendo este reto: perdi la posicion del card tras el clic (capturas descuadradas)")
    if (!reconocido && geoFiable) {
        Fase("Reto de banderas: aprendiendo...")
        tKey := dirApre . "\_tmp_nombre.png"
        tF1  := dirApre . "\_tmp_flag1.png"
        tF2  := dirApre . "\_tmp_flag2.png"
        tF3  := dirApre . "\_tmp_flag3.png"
        fcw := 84
        fch := 68
        ; los CUATRO retornos encadenados: si una captura falla, su _tmp
        ; conserva el fichero del reto ANTERIOR y se aprenderia el nombre de
        ; un pais junto a la bandera de otro
        okCap := GuardarZonaPNG(lineaX1, lineaY1, lineaW, lineaH, tKey)
        okCap := okCap && GuardarZonaPNG(posX1 - fcw // 2, posY - 19, fcw, fch, tF1)
        okCap := okCap && GuardarZonaPNG(posX2 - fcw // 2, posY - 19, fcw, fch, tF2)
        okCap := okCap && GuardarZonaPNG(posX3 - fcw // 2, posY - 19, fcw, fch, tF3)
        if (!okCap)
            Log("AVISO: fallo alguna captura de aprendizaje; este reto no se aprendera")
    }

    ; --- 3) Recorrido secuencial hasta que el reto cierre ---
    ; 'errSeguidos' cuenta las veces SEGUIDAS que no se pudo medir nada (Edge
    ; sin geometria utilizable o err 2 de busqueda). Sin el, un Edge cerrado o
    ; minimizado a media prueba se llevaba los 30 intentos enteros clickeando
    ; a ciegas -con CoordMode Screen- sobre lo que ocupe ahora esas
    ; coordenadas. Solo vuelve a 0 cuando una comprobacion responde de verdad.
    intentos := 0
    errSeguidos := 0
    While (intentos < maxIntentosBandera) {
        EsperarSiPausado()
        ; Guardia PREVIA al clic, igual que en el penalti: WinExist no basta
        ; (una ventana MINIMIZADA sigue existiendo), hay que exigir geometria.
        gx1 := 0
        gy1 := 0
        gx2 := 0
        gy2 := 0
        RectEdge(edgeHwnd, gx1, gy1, gx2, gy2)
        if (!WinExist("ahk_id " . edgeHwnd) || gx2 - gx1 < 1 || gy2 - gy1 < 1) {
            errSeguidos++
            if (errSeguidos >= 3) {
                Log("Prueba bandera: Edge no es utilizable (cerrado o minimizado); abandono sin clickear a ciegas")
                return 2
            }
            Sleep, 500
            continue   ; sin intentos++: no consume tope, pero errSeguidos acota el bucle
        }
        intentos++
        idx := Mod(intentos - 1, 3) + 1
        cx := (idx = 1) ? posX1 : ((idx = 2) ? posX2 : posX3)
        Random, rx, -12, 12
        Random, ry, -10, 10
        Clic(cx + rx, posY + ry)
        Log("Prueba #" . intentos . ": click slot " . ((idx = 1) ? "IZQUIERDA" : ((idx = 2) ? "CENTRO" : "DERECHA")))
        Sleep, %esperaBandera%

        nfx := ""
        nfy := ""
        if (!RetoBanderaSigue(edgeHwnd, det, tolBandera, nfx, nfy)) {
            ; superada: la bandera del slot 'idx' era la correcta -> aprender
            if (okCap && !reconocido)
                AprenderPar(tKey, (idx = 1) ? tF1 : ((idx = 2) ? tF2 : tF3))
            Log("PRUEBA DE BANDERA superada tras " . intentos . " intento(s)")
            Sleep, 800
            return 1
        }
        ; sigue presente -> refrescar posicion del card (el shake pudo moverlo)
        if (nfx = "") {
            ; RetoBanderaSigue devuelve true con fx VACIO solo cuando fue
            ; err 2: no se pudo buscar. Puntual se tolera; persistente
            ; significa que se esta clickeando sin poder comprobar nada.
            errSeguidos++
            if (errSeguidos >= 3) {
                Log("Prueba bandera: 3 comprobaciones seguidas con ERROR de busqueda; abandono sin seguir clickeando")
                return 2
            }
        } else {
            errSeguidos := 0
            hx := nfx - quizRef.dx
            hy := nfy - quizRef.dy
            CalcularSlotsQuiz(hx, hy, posX1, posX2, posX3, posY)
        }
    }
    Log("Prueba bandera: tope de " . maxIntentosBandera . " intentos (reto SIN resolver)")
    return 2
}

; Guarda el par (imagen de la linea <-> bandera correcta) con el siguiente
; indice LIBRE y lo agrega a 'aprendidas'. Respeta el tope 'maxAprendidas'
; (0 = sin tope). Devuelve true si el par quedo guardado.
AprenderPar(tKey, srcFlag) {
    global aprendidas, dirApre, maxAprendidas
    if (maxAprendidas > 0 && aprendidas.Length() >= maxAprendidas) {
        Log("Tope de banderas aprendidas (" . maxAprendidas . ") alcanzado; no guardo el par")
        return false
    }
    n := ProximoIdxAprendida()
    nf := dirApre . "\nombre_" . n . ".png"
    ff := dirApre . "\bandera_" . n . ".png"
    FileCopy, %tKey%, %nf%, 1
    okCopia := (ErrorLevel = 0)
    FileCopy, %srcFlag%, %ff%, 1
    okCopia := okCopia && (ErrorLevel = 0)
    if (!okCopia) {
        ; medio par en disco seria peor que ninguno: se descarta entero
        Log("AVISO: fallo la copia del par aprendido #" . n . "; lo descarto")
        FileDelete, %nf%
        FileDelete, %ff%
        return false
    }
    fw := 0
    fh := 0
    TamanoImagen(ff, fw, fh)
    aprendidas.Push({idx: n, nom: nf, flag: ff, fw: fw, fh: fh, fallos: 0})
    Log("Bandera APRENDIDA #" . n . " (total " . aprendidas.Length() . ")")
    return true
}

; Siguiente indice libre para un par aprendido: max(indices) + 1, NO
; Length()+1 (con huecos se pisarian pares existentes). Mira la lista Y el
; disco, por si en 'aprendidas' faltara algun idx.
ProximoIdxAprendida() {
    global aprendidas, dirApre
    maxIdx := 0
    For i, a in aprendidas {
        n := a.idx
        if n is not integer
            continue
        if (n + 0 > maxIdx)
            maxIdx := n + 0
    }
    Loop, Files, %dirApre%\nombre_*.png
    {
        SplitPath, A_LoopFileName, , , , baseNom
        idxTxt := SubStr(baseNom, 8)      ; "nombre_" son 7 caracteres
        if idxTxt is not integer
            continue
        if (idxTxt + 0 > maxIdx)
            maxIdx := idxTxt + 0
    }
    return maxIdx + 1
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

; Region de la linea "Toca la bandera de X" (la clave del aprendizaje) a
; partir de la esquina del card. Se recalcula tras cada shake.
CalcularLineaQuiz(hx, hy, ByRef lineaX1, ByRef lineaY1, ByRef lineaW, ByRef lineaH) {
    global quizRef
    lineaX1 := hx + Round(quizRef.w * 0.08)
    lineaY1 := hy + Round(quizRef.h * 0.36)
    lineaW  := Round(quizRef.w * 0.84)
    lineaH  := Round(quizRef.h * 0.18)
}

; Sigue el reto de banderas en pantalla? Escaneo COMPLETO con doble
; confirmacion (evita falsos negativos por la animacion de shake/cierre).
; Devuelve true si sigue presente y deja su posicion en fx/fy.
; Un err 2 (busqueda fallida) cuenta como PRESENTE: darlo por superado
; aprenderia un par equivocado. En ese caso fx/fy quedan vacios, porque no
; hay posicion fiable que devolver (el llamador debe mirarlo). Las dos
; pasadas van por EjecutarBusqueda: con un ImageSearch suelto, la region
; 0,0,0,0 de un Edge minimizado seria "no esta" y esta funcion daria el
; reto por superado, que es justo el caso que NO debe confundirse.
RetoBanderaSigue(edgeHwnd, det, tol, ByRef fx, ByRef fy) {
    fx := ""
    fy := ""
    x1 := 0
    y1 := 0
    x2 := 0
    y2 := 0
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    r := EjecutarBusqueda(det, tol, x1, y1, x2, y2)
    if (r.err = 0) {
        fx := r.x
        fy := r.y
        return true
    }
    if (r.err = 2) {
        Log("Reto bandera: ERROR de busqueda (region/imagen); lo doy por PRESENTE")
        return true
    }
    Sleep, 300
    RectEdge(edgeHwnd, x1, y1, x2, y2)
    r := EjecutarBusqueda(det, tol, x1, y1, x2, y2)
    if (r.err = 0) {
        fx := r.x
        fy := r.y
        return true
    }
    if (r.err = 2) {
        Log("Reto bandera: ERROR de busqueda en la 2a pasada; lo doy por PRESENTE")
        return true
    }
    return false
}

; Mide la fila de banderas dentro de la captura del panel del quiz con
; MedirSlotsQuiz() (GDI+ nativo, ~200 ms; la version en PowerShell tardaba
; ~1.268 ms). Cachea n / fy / x1..xn en <base>_geo.ini y solo re-mide si la
; captura es mas nueva que el ini. Devuelve {ok, fy, xs}.
PrepararGeoQuiz(img) {
    SplitPath, img, , dir, , base
    info := dir . "\" . base . "_geo.ini"
    necesita := !FileExist(info)
    if (!necesita) {
        FileGetTime, tImg, %img%, M
        FileGetTime, tInfo, %info%, M
        necesita := (tImg > tInfo)
    }
    if (necesita) {
        fy := 0
        xs := []
        t := A_TickCount
        okMed := MedirSlotsQuiz(img, fy, xs)
        n := xs.Length()
        Log("Medida de slots del quiz: " . ((okMed && n >= 3) ? "OK (" . n . " grupos)" : "FALLO") . " (" . (A_TickCount - t) . " ms)")
        if (okMed && n >= 3) {
            ; formato del ini: cuantos / fy / un centro x por linea
            txt := n . "`n" . fy . "`n"
            Loop, %n%
                txt .= xs[A_Index] . "`n"
            ; Se escribe por handle en UTF-8-RAW, no con FileAppend: FileAppend
            ; hereda el FileEncoding del HILO (click_suiza lo deja en UTF-8 al
            ; escribir el log de emergencia) y entonces crea el ini CON BOM. Al
            ; releerlo desde un hilo en ANSI, la primera linea deja de ser
            ; numerica y la geometria medida se perderia en silencio.
            f := FileOpen(info, "w", "UTF-8-RAW")
            if (IsObject(f)) {
                f.Write(txt)
                f.Close()
            } else {
                Log("AVISO: no pude escribir la geometria del quiz en " . info)
            }
        }
    }
    if (!FileExist(info))
        return {ok: false}
    FileRead, txt, %info%
    p := StrSplit(txt, "`n", "`r")
    ; Todo lo que se lee del ini se valida: un fichero truncado daria centros
    ; vacios y se clickearia en la esquina del card en vez de en las banderas.
    vn := p[1]
    if vn is not number
        return {ok: false}
    if (vn + 0 < 3)
        return {ok: false}
    vy := p[2]
    if vy is not number
        return {ok: false}
    xs := []
    Loop, 3
    {
        v := p[2 + A_Index]
        if v is not number
            return {ok: false}
        xs.Push(v + 0)
    }
    return {ok: true, fy: vy + 0, xs: xs}
}
