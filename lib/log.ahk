; ============================================================
;  Log en fichero + panel de estado, y publicacion de la FASE actual
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
;
;  RENDIMIENTO (P6). Medido con la misma GUI del proyecto, 3 rondas de
;  200 lineas, coste por linea:
;      FileAppend ................ 2,89-2,97 ms   <-- el 92% del coste
;      FileOpen + .Write() ...... 0,00 ms
;      recorte + GuiControl ...... 0,31 ms
;  Es decir: abrir/cerrar el fichero en cada linea era el unico culpable;
;  el repintado del panel NO lo es y no hay que "optimizarlo". Por eso se
;  escribe siempre por el handle ya abierto (global 'logHandle') y se
;  vuelca a disco cada 50 lineas O cada 2 segundos, lo que llegue antes.
;  Las dos condiciones hacen falta: solo por lineas, una fase tranquila
;  (espera de Cloudflare, bucle de penalti, pausa con F9) tarda minutos en
;  juntar 50 y el log estaria vacio en disco justo cuando vas a mirarlo;
;  solo por tiempo, una rafaga escribiria mas veces de la cuenta.
;
;  CODIFICACION (G2). click_suiza.ahk rota el log anterior a
;  click_suiza.prev.log y abre el nuevo con
;      logHandle := FileOpen(logFile, "w", "UTF-8")   ; "w", no "a": ya rota
;  para que los caracteres no ASCII se guarden intactos (antes el titulo
;  'Microsoft(R) Edge' perdia el simbolo de marca registrada porque se
;  escribia en ANSI). El camino de emergencia con FileAppend fija su
;  propio FileEncoding, UTF-8 para no reintroducir el problema, y LO
;  RESTAURA al salir: FileEncoding es por HILO y dura hasta que el hilo
;  acaba, asi que dejarlo puesto le cambiaria la codificacion a espaldas
;  del llamador a TODOS los FileRead/FileAppend posteriores de ese hilo
;  (Fase(), los .info de los recortes, ultima_pos.ini...). Comprobado
;  ejecutandolo: sin restaurar, A_FileEncoding se queda en UTF-8 despues
;  de un solo Log().
;
;  FIN DE LINEA. Se escribe `r`n EXPLICITO en las dos rutas. File.Write NO
;  traduce `n, asi que escribir solo `n dejaba un .log con LF suelto -que el
;  Bloc de notas viejo pinta en una sola linea- e INCOHERENTE con la ruta de
;  emergencia, que si ponia CRLF en el mismo fichero. Ademas el repo
;  normaliza a CRLF (.editorconfig y .gitattributes) y el log es un artefacto
;  de cara al usuario: el README le dice que lo lea y la plantilla de issue
;  le pide pegar sus ultimas lineas.
;  La linea se normaliza ENTERA (no solo su final) y la cadena ya normalizada
;  es la que va a las DOS rutas. Motivo, medido ejecutando AHK: FileAppend
;  solo traduce `n -> `r`n cuando el texto NO trae ya ningun `r`n; en cuanto
;  aparece uno deja de traducir el resto.
;      FileAppend, uno`nsegunda`n    -> 0D0A ... 0D0A   (traduce)
;      FileAppend, uno`r`ndos`n      -> 0D0A ... 0A     (NO traduce el `n)
;  O sea que confiar en esa traduccion con mensajes MULTILINEA (el volcado de
;  F12, el aviso de Cloudflare) era fragil. Normalizando antes, las dos rutas
;  escriben exactamente lo mismo y ya no dependen de ese detalle.
;
;  NIVELES (U2).  Log(msg, "info")  -> fichero Y panel
;                 Log(msg, "debug") -> SOLO fichero
;  El diagnostico repetitivo (el 89% de las lineas del log real) ya no
;  ahoga las 9 lineas visibles del panel. El fichero SIEMPRE lo recibe
;  todo: es la evidencia para depurar despues. La config nivelLog solo
;  decide si el diagnostico se ve TAMBIEN en el panel:
;      nivelLog = "info"  (defecto) -> panel limpio, solo lineas "info"
;      nivelLog = "debug"           -> el panel muestra tambien el debug
; ============================================================

; Log con hora, milisegundos y delta desde la linea anterior.
Log(msg, nivel := "info") {
    global logBuffer, lastTick, logFile, logHandle, logLineas, nivelLog
    static cola := []              ; ultimos mensajes que van al panel
    static maxCola := 9            ; LINEAS FISICAS de cola: el Edit da 16 y la
                                   ; cabecera de estado gasta 4 + el separador
    static volcadoCadaLineas := 50 ; lineas entre volcados a disco
    static volcadoCadaMs := 2000   ; ...o milisegundos, lo que llegue antes
    static tVolcado := 0           ; A_TickCount del ultimo volcado
    elPrevio := ErrorLevel  ; Log() no debe pisar el ErrorLevel del llamador

    esDebug := (nivel = "debug")
    ; El fichero se lleva TODAS las lineas, sea cual sea el nivel; nivelLog
    ; solo abre o cierra el panel al diagnostico (ver cabecera).
    alPanel := (!esDebug || nivelLog = "debug")

    now := A_TickCount
    delta := (lastTick = 0) ? 0 : (now - lastTick)
    lastTick := now
    FormatTime, hora,, HH:mm:ss
    linea := "[" . hora . "." . A_MSec . "] (+" . delta . " ms) " . msg

    ; CRLF EXPLICITO, y la MISMA cadena para las dos rutas de escritura:
    ; File.Write no traduce `n, y la traduccion de FileAppend se apaga en
    ; cuanto el texto trae un `r`n (ver cabecera), asi que el fichero acababa
    ; mezclando finales de linea. Se normaliza la linea ENTERA y no solo su
    ; final, porque los mensajes MULTILINEA (el volcado de F12, el aviso de
    ; Cloudflare) llevan `n dentro. El primer StrReplace deshace los `r`n que
    ; ya lo fueran, para no escribir `r`r`n.
    salida := StrReplace(StrReplace(linea, "`r`n", "`n"), "`n", "`r`n") . "`r`n"

    ; --- Fichero ---
    if (IsObject(logHandle)) {
        logHandle.Write(salida)
        logLineas := ((logLineas = "") ? 0 : logLineas) + 1
        ; Volcado por lineas O por tiempo (ver cabecera). tVolcado empieza en
        ; 0, asi que la primera linea de la ejecucion baja a disco enseguida.
        if (logLineas >= volcadoCadaLineas || (now - tVolcado) >= volcadoCadaMs) {
            logLineas := 0
            tVolcado := now
            ; Leer __Handle obliga a AHK a vaciar su buffer interno al disco
            ; (metodo documentado); asi el log es legible mientras corre el bot.
            volcado := logHandle.__Handle
        }
    } else {
        ; Aun no hay handle (arranque temprano) o fallo la apertura: no
        ; perdemos la linea, que es el unico fallo que seria invisible.
        ; FileEncoding es por HILO, por eso se fija aqui cada vez y no con un
        ; 'static': un timer o un hotkey estrenan hilo y volverian a ANSI.
        ; Y se restaura, o el resto del hilo del llamador escribiria en UTF-8
        ; sin saberlo (ver cabecera). A_FileEncoding vacio = ANSI del sistema,
        ; y 'FileEncoding' con el parametro vacio vuelve justo a ese ANSI.
        ; 'salida' ya trae el CRLF puesto: no se deja en manos de la
        ; traduccion de FileAppend, que se desactiva sola con los mensajes
        ; multilinea (ver cabecera).
        encPrevia := A_FileEncoding
        FileEncoding, UTF-8
        FileAppend, %salida%, %logFile%
        FileEncoding, %encPrevia%
    }

    ; --- Panel: por defecto solo "info"; el diagnostico se queda en el
    ;     fichero salvo que la config pida nivelLog = "debug" ---
    if (alPanel) {
        cola.Push(linea)
        ; Recorte por LINEAS FISICAS, no por mensajes. Log() recibe cadenas
        ; MULTILINEA (el volcado de F12 trae 5-6 lineas, el aviso de
        ; Cloudflare 3), asi que contar mensajes NO acota el alto del panel:
        ; un solo volcado desbordaba el Edit. Y ese Edit no tiene VScroll, es
        ; ReadOnly y la ventana lleva WS_EX_TRANSPARENT, o sea que el usuario
        ; no puede desplazarlo: las lineas que se pierden son las del FINAL,
        ; justo las mas nuevas.
        total := 0
        Loop, % cola.Length() {
            StrReplace(cola[A_Index], "`n", "`n", nSaltos)
            total += nSaltos + 1
        }
        ; La cola nunca se vacia del todo: si un unico mensaje ya pasa del
        ; hueco, se muestra ese (lo recortara el Edit) antes que nada.
        while (cola.Length() > 1 && total > maxCola) {
            StrReplace(cola[1], "`n", "`n", nSaltos)
            total -= nSaltos + 1
            cola.RemoveAt(1)
        }
        texto := ""
        for i, ln in cola
            texto .= ((i = 1) ? "" : "`n") . ln
        logBuffer := texto
        PanelPintar()
    }

    ErrorLevel := elPrevio
}

; Cabecera fija del panel: recibe una cadena YA formateada (varias lineas)
; con pais, estrategia, clicks y clicks/s, ventana, banderas aprendidas,
; resets y atajos. El orquestador la refresca una vez por rafaga; se guarda
; para que Log() pueda repintar cabecera + cola sin recibirla de nuevo.
PanelEstado(campos) {
    PanelCabecera(campos, true)
    PanelPintar()
}

; Almacen de la cabecera del panel. Con 'asignar' falso solo consulta;
; se usa un static aqui para que Log() y PanelEstado() compartan el valor
; sin necesidad de una global nueva.
PanelCabecera(nueva := "", asignar := false) {
    static cab := ""
    if (asignar)
        cab := nueva
    return cab
}

; Repinta el Edit 'StatusText' de la GUI LogMsg (la crea click_suiza.ahk):
; cabecera de estado arriba, ultimas lineas de log debajo. Si la GUI todavia
; no existe, GuiControl solo pone ErrorLevel y no pasa nada.
PanelPintar() {
    global logBuffer
    elPrevio := ErrorLevel
    cab := PanelCabecera()
    if (cab = "")
        texto := logBuffer
    else
        texto := cab . "`n" . "------------------------------------------------------------" . "`n" . logBuffer
    GuiControl, LogMsg:, StatusText, %texto%
    ErrorLevel := elPrevio
}

; Cierra el handle del log volcando lo que quede en el buffer.
; click_suiza.ahk la registra con OnExit; llamarla dos veces es inofensivo.
CerrarLog() {
    global logHandle
    if (IsObject(logHandle)) {
        logHandle.Close()
        logHandle := ""
    }
}

; Publica la FASE actual en un archivo compartido; tools\grabar_demo.ahk lo
; lee y lo superpone como rotulo en el video. Solo escribe cuando cambia y
; nunca aborta el bot: si el fichero esta ocupado se deja el rotulo anterior
; y se reintenta en la siguiente llamada.
Fase(txt) {
    static ultima := ""
    if (txt = ultima)
        return
    elPrevio := ErrorLevel
    f := A_Temp . "\click_suiza_fase.txt"
    FileDelete, %f%
    FileAppend, %txt%, %f%
    if (!ErrorLevel)
        ultima := txt   ; solo damos la fase por publicada si se escribio
    ErrorLevel := elPrevio
}
