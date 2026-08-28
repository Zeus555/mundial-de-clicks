; ============================================================
;  Captura y muestreo de pantalla con GDI / GDI+
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
;
;  Ninguna funcion de este fichero llama a Log(): HashZona corre
;  miles de veces por minuto y esta en el camino caliente.
; ============================================================

; ------------------------------------------------------------
;  Hash de zona (camino caliente)
; ------------------------------------------------------------

; Maximo comun divisor (Euclides). Solo lo usa HashZona, para elegir un
; paso de muestreo que no deje columnas sin visitar.
Mcd(a, b) {
    While (b) {
        t := Mod(a, b)
        a := b
        b := t
    }
    return a
}

; Hash de una zona de pantalla: la captura en una sola pasada con GDI
; (BitBlt) y suma un muestreo de sus bytes. Comparar dos hashes dice si
; la zona cambio (hubo animacion) o quedo estatica.
;
; Los objetos GDI (DC de pantalla, DC de memoria, bitmap, cabecera y
; buffer de bits) se guardan en 'static' y solo se rehacen si cambia el
; tamano pedido o la resolucion de pantalla. El piso de ~7 ms es el
; coste de leer del DC del escritorio y NO depende del area, asi que
; encoger la zona no ayuda: lo que ayuda es no rehacer los objetos y no
; recorrer decenas de miles de posiciones. El paso de muestreo se
; calcula para dar ~2.000 muestras sea cual sea el area, y ademas se
; ajusta para ser primo con el ancho (si no, el muestreo repetiria
; siempre las mismas columnas y el hash seria ciego al resto).
HashZona(x, y, w, h) {
    static hdcScreen := 0, hdcMem := 0, hbm := 0, obm := 0
    static cw := 0, ch := 0, csw := 0, csh := 0
    static sizeBits := 0, paso := 4, pBits := 0
    static bi, bits
    if (w < 1 || h < 1)
        return 0
    if (w != cw || h != ch || A_ScreenWidth != csw || A_ScreenHeight != csh) {
        ; la geometria cambio: suelta lo viejo y rehaz los objetos GDI
        if (hdcMem) {
            DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
            DllCall("DeleteObject", "Ptr", hbm)
            DllCall("DeleteDC", "Ptr", hdcMem)
        }
        if (hdcScreen)
            DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
        hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
        hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
        hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", w, "Int", h, "Ptr")
        obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
        VarSetCapacity(bi, 40, 0)
        NumPut(40, bi, 0, "UInt")
        NumPut(w, bi, 4, "Int")
        NumPut(-h, bi, 8, "Int")     ; top-down
        NumPut(1, bi, 12, "UShort")
        NumPut(32, bi, 14, "UShort") ; 32 bpp
        NumPut(0, bi, 16, "UInt")    ; BI_RGB
        sizeBits := w * h * 4
        ; Relleno a 0: se paga UNA vez por cambio de geometria (en la
        ; practica, una vez por ejecucion), no en cada llamada, asi que no
        ; toca el camino caliente. Sin el, si BitBlt o GetDIBits fallan en
        ; la primera pasada se sumaria memoria sin inicializar y el hash
        ; saldria arbitrario en vez de estable.
        VarSetCapacity(bits, sizeBits, 0)
        pBits := &bits
        ; presupuesto fijo de ~2.000 muestras, alineado a 4 bytes
        paso := (sizeBits // 2000) & (~3)
        if (paso < 4)
            paso := 4
        ; El recorrido salta 'paso // 4' PIXELES sobre el buffer plano, asi
        ; que solo visita las columnas multiplo de mcd(paso // 4, w). Si
        ; comparten divisor la zona queda medio ciega: el hash no ve nunca
        ; lo que pasa en el resto de columnas. Medido con h=255: w=560 da
        ; 560/560 columnas (bien), pero w=320 da 8/320 y w=64 da 8/64. Como
        ; el ancho sale del tamano del boton detectado, no es un caso
        ; teorico. Baja el paso hasta que sean primos entre si; termina
        ; siempre, porque con paso=4 el salto es 1 pixel y mcd(1, w) = 1.
        While (paso > 4 && Mcd(paso // 4, w) > 1)
            paso -= 4
        cw := w
        ch := h
        csw := A_ScreenWidth
        csh := A_ScreenHeight
    }
    DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcScreen, "Int", x, "Int", y, "UInt", 0x00CC0020)
    DllCall("GetDIBits", "Ptr", hdcMem, "Ptr", hbm, "UInt", 0, "UInt", h, "Ptr", pBits, "Ptr", &bi, "UInt", 0)
    sum := 0
    p := 0
    While (p < sizeBits) {
        sum := Mod(sum + NumGet(pBits + 0, p, "UInt"), 4294967296)
        p += paso
    }
    return sum
}

; ------------------------------------------------------------
;  Ciclo de vida de GDI+
; ------------------------------------------------------------

; Guarda/lee el token de GDI+. Es solo el 'static' compartido por
; IniciarGdiPlus y CerrarGdiPlus (las funciones no comparten statics).
; Con 'nuevo' >= 0 lo escribe; sin argumento solo lo devuelve.
TokenGdiPlus(nuevo := -1) {
    static token := 0
    if (nuevo >= 0)
        token := nuevo
    return token
}

; Arranca GDI+ una sola vez. Idempotente: si ya estaba arrancado
; devuelve el mismo token. Devuelve 0 si fallo.
IniciarGdiPlus() {
    tok := TokenGdiPlus()
    if (tok)
        return tok
    if (!DllCall("GetModuleHandle", "Str", "gdiplus", "Ptr"))
        DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    ; GdiplusStartupInput: 24 bytes en x64, 16 en x86 (reservamos 24)
    VarSetCapacity(si, 24, 0)
    NumPut(1, si, 0, "UInt")   ; GdiplusVersion = 1
    nuevo := 0
    est := DllCall("gdiplus\GdiplusStartup", "PtrP", nuevo, "Ptr", &si, "Ptr", 0)
    if (est != 0 || !nuevo)
        return 0
    return TokenGdiPlus(nuevo)
}

; Cierra GDI+ si estaba arrancado y olvida el token.
CerrarGdiPlus() {
    tok := TokenGdiPlus()
    if (tok) {
        DllCall("gdiplus\GdiplusShutdown", "Ptr", tok)
        TokenGdiPlus(0)
    }
}

; CLSID del encoder PNG, resuelto una sola vez: CLSIDFromString es caro
; y el valor nunca cambia. Devuelve la direccion de un buffer estatico.
ClsidPNG() {
    static clsid, listo := false
    if (!listo) {
        VarSetCapacity(clsid, 16, 0)
        DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", &clsid)
        listo := true
    }
    return &clsid
}

; ------------------------------------------------------------
;  Imagenes: abrir, medir, guardar
; ------------------------------------------------------------

; Guarda una zona de pantalla a PNG usando GDI+ (nativo, sin procesos
; externos). AHK es DPI-aware, asi que captura pixeles fisicos igual que
; ImageSearch. Devuelve true si se guardo.
;
; Escribe SIEMPRE a un temporal y solo mueve al destino si el guardado
; salio bien. GdipSaveImageToFile no sobreescribe de forma fiable, asi
; que hay que borrar el destino ANTES de llamarlo; hacerlo sobre el
; fichero final convertia cualquier fallo (permisos, disco lleno,
; fichero en uso) en la PERDIDA de la plantilla que ya funcionaba, y el
; arranque siguiente moria con "No se encontro la imagen del boton".
; Con el temporal, un fallo deja intacto lo que hubiera en el destino.
GuardarZonaPNG(x, y, w, h, archivo) {
    if (w < 1 || h < 1)
        return false
    if (!IniciarGdiPlus())
        return false
    ; el PID en el nombre evita que dos scripts del proyecto corriendo a
    ; la vez (el bot, el capturador, tools\banco.ahk) se pisen el temporal
    tmp := A_Temp . "\ahk_zona_" . DllCall("GetCurrentProcessId", "UInt") . ".png"
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", w, "Int", h, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", hdcScreen, "Int", x, "Int", y, "UInt", 0x00CC0020)
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    pBitmap := 0
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "PtrP", pBitmap)
    ret := 1
    if (pBitmap) {
        FileDelete, %tmp%
        ret := DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBitmap, "WStr", tmp, "Ptr", ClsidPNG(), "Ptr", 0)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    }
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
    if (ret != 0 || !FileExist(tmp)) {
        FileDelete, %tmp%
        return false
    }
    ; FileMove con sobreescritura; comprobado que tambien mueve ENTRE
    ; volumenes, que es el caso normal (A_Temp esta en C: y las plantillas
    ; en el disco del proyecto).
    FileMove, %tmp%, %archivo%, 1
    errMov := ErrorLevel        ; ErrorLevel se pisa en el comando siguiente
    if (errMov) {
        FileDelete, %tmp%
        return false
    }
    return true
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

; Abre un fichero de imagen como bitmap de GDI+. Devuelve el puntero o
; 0 si fallo. Hay que cerrarlo siempre con CerrarBitmap (mientras viva
; el bitmap el fichero queda bloqueado).
AbrirBitmap(ruta) {
    if (!IniciarGdiPlus())
        return 0
    pBitmap := 0
    if (DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", ruta, "PtrP", pBitmap) != 0)
        return 0
    return pBitmap
}

; Libera un bitmap de GDI+
CerrarBitmap(pBitmap) {
    if (pBitmap)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
}

; ------------------------------------------------------------
;  Ancla de deteccion y recorte
; ------------------------------------------------------------

; Elige el pixel por el que se ancla el recorte de deteccion y devuelve
; su posicion en fx, fy. Recorrido por filas: gana el mas ALTO y, dentro
; de una fila, el mas a la IZQUIERDA.
;
; El ancla tiene que cumplir DOS cosas, no una:
;
; 1) DISTINTIVA, para que la busqueda sea rapida. ImageSearch descarta
;    candidatos por el pixel (0,0) del recorte, asi que cuanto mas raro
;    sea ese color en lo que haya en pantalla, antes descarta. Criterio
;    de "rara": max(R,G,B) - min(R,G,B) mayor que 70 y max mayor que 90.
;    OJO con cuanto pesa esto de verdad: ver la tabla MEDIDA en la
;    cabecera de la funcion, mas abajo. Entre un ancla casi blanca y una
;    saturada la diferencia real fue del 3%, no de un factor de tres.
;    La saturacion es solo un PROXY de "rara": lo que de verdad importa
;    es el contraste con la pagina, y mucho.click es oscura.
;
; 2) ESTABLE, para que la deteccion sea CORRECTA. Anclar por saturacion
;    a secas elegia en images\penalti.png el pixel (244,67), que cae
;    sobre el GUANTE del portero: el unico elemento que se MUEVE en esa
;    escena. Con el ancla montada en un sprite animado la deteccion se
;    vuelve intermitente segun el fotograma y, peor, el origen del card
;    se calcula restando el desfase del ancla, asi que todo lo que
;    cuelga de el (las tres areas de tiro del penalti) se desplaza con
;    el guante.
;
;    El discriminador barato entre decorado y sprite es la ABUNDANCIA
;    del color: el decorado estatico (cesped, marco de la porteria,
;    relleno del boton) ocupa areas grandes, mientras que un sprite es
;    un blob pequeno con color propio. Medido en images\penalti.png
;    (520x142): el cesped ocupa el 47% de la imagen y el marco blanco el
;    5,8%, pero NINGUN tono del guante pasa de 92 pixeles (0,12%). Se
;    exige por tanto que el color del ancla se repita en al menos el
;    0,5% de la imagen, contado sobre un histograma cuantizado a 5 bits
;    por canal (32768 cubos).
;    De propina, la abundancia descarta tambien los pixeles de ANTIALIAS
;    de los bordes, que por definicion son colores casi unicos: en
;    images\suiza_btn.png el ancla pasa del borde degradado (124,16,12,
;    2 pixeles en toda la imagen) al rojo pleno (255,0,0, 1712 pixeles).
;
; NO se exige ademas "vecindario uniforme": medido, esa regla EMPEORA
; images\prueba_bandera.png, porque mueve el ancla del texto fijo de la
; cabecera al nombre del pais, que cambia en cada reto. La abundancia ya
; cubre el caso del antialias, que es lo unico que aportaba.
;
; Orden de preferencia, los cuatro niveles resueltos en la misma pasada:
;   1. saturada y abundante        <- lo que se busca (rapida y estable)
;   2. brillante (max > 180) y abundante   <- estable; el coste es casi igual
;   3. saturada a secas            <- imagenes sin ningun color repetido
;   4. brillante a secas           <- ultimo respaldo (criterio historico)
;
; POR QUE EL NIVEL 2 VA POR ENCIMA DEL 3, que es lo contrario de lo que
; parece: la ABUNDANCIA del color dentro de la propia plantilla es el mejor
; indicio disponible de que el ancla cae sobre una superficie ESTABLE y no
; sobre un objeto pequeno que se anima. Caso real que lo motiva:
; images\penalti.png solo tiene 1.402 pixeles saturados y NINGUNO abundante
; (umbral 369 = 0,5% del area), porque su unico elemento saturado es el
; GUANTE del portero -- justo lo que se mueve durante la prueba. Anclar ahi
; hace la deteccion intermitente.
;
; Y el precio de preferir estabilidad es despreciable. MEDIDO sobre el
; escritorio completo, mismo recorte de 160x36 de penalti.png, 5 repeticiones:
;   marco de la porteria RGB(244,246,248) -> 200 ms
;   guante               RGB(128,71,175)  -> 194 ms   (3% mas rapido)
;   campo verde          RGB(15,60,35)    -> 15.259 ms
; O sea: entre "casi blanca" y "saturada" hay un 3%, no un factor de tres.
; Lo catastrofico es una ancla OSCURA, y por eso 'esOscura' NO es un criterio
; valido aqui: mucho.click es una pagina oscura y un pixel oscuro no descarta
; nada. La regla real no es "saturado" sino "raro en lo que haya en pantalla",
; que depende del sitio; la saturacion solo es un proxy razonable.
; Si no hay ninguna devuelve fx=0, fy=0: nunca falla por no encontrar
; ancla. Devuelve false solo si no pudo leer la imagen.
;
; Cuesta DOS pasadas (histograma + eleccion) en vez de una con salida
; temprana. Solo corre al (re)generar el recorte -unos cientos de ms en
; la plantilla mas grande-, nunca en el bucle de clicks: el resultado
; queda en images\*_det.png.
PrimerPixelAncla(ruta, ByRef fx, ByRef fy) {
    fx := 0
    fy := 0
    pBitmap := AbrirBitmap(ruta)
    if (!pBitmap)
        return false
    w := 0
    h := 0
    DllCall("gdiplus\GdipGetImageWidth", "Ptr", pBitmap, "UIntP", w)
    DllCall("gdiplus\GdipGetImageHeight", "Ptr", pBitmap, "UIntP", h)
    if (w < 1 || h < 1) {
        CerrarBitmap(pBitmap)
        return false
    }
    VarSetCapacity(rect, 16, 0)
    NumPut(0, rect, 0, "Int")
    NumPut(0, rect, 4, "Int")
    NumPut(w, rect, 8, "Int")
    NumPut(h, rect, 12, "Int")
    VarSetCapacity(bd, 32, 0)
    ; ImageLockModeRead = 1, PixelFormat32bppARGB = 0x26200A
    if (DllCall("gdiplus\GdipBitmapLockBits", "Ptr", pBitmap, "Ptr", &rect, "UInt", 1, "Int", 0x26200A, "Ptr", &bd) != 0) {
        CerrarBitmap(pBitmap)
        return false
    }
    stride := NumGet(bd, 8, "Int")
    scan0 := NumGet(bd, 16, "Ptr")

    ; --- 1) histograma de color cuantizado a 5 bits por canal ---
    ; 32768 cubos x 4 bytes = 128 KB, reservados y puestos a cero de una vez.
    ; Cuantizar (y no contar el color exacto) es lo que agrupa el degradado
    ; de una misma superficie en un punado de cubos en vez de en cientos.
    VarSetCapacity(hist, 32768 * 4, 0)
    y := 0
    While (y < h) {
        fila := scan0 + y * stride
        x := 0
        While (x < w) {
            px := NumGet(fila + 0, x * 4, "UInt")   ; BGRA
            cubo := (((px >> 19) & 31) << 10) | (((px >> 11) & 31) << 5) | ((px >> 3) & 31)
            NumPut(NumGet(hist, cubo * 4, "UInt") + 1, hist, cubo * 4, "UInt")
            x += 1
        }
        y += 1
    }
    minCuenta := (w * h) // 200          ; 0,5% del area
    if (minCuenta < 32)                  ; suelo para plantillas diminutas
        minCuenta := 32

    ; --- 2) eleccion, anotando los cuatro niveles en una sola pasada ---
    n1x := -1
    n1y := 0
    n2x := -1
    n2y := 0
    n3x := -1
    n3y := 0
    n4x := -1
    n4y := 0
    y := 0
    While (y < h) {
        fila := scan0 + y * stride
        x := 0
        While (x < w) {
            px := NumGet(fila + 0, x * 4, "UInt")   ; BGRA
            b := px & 0xFF
            g := (px >> 8) & 0xFF
            r := (px >> 16) & 0xFF
            mx := (r > g) ? r : g
            if (b > mx)
                mx := b
            mn := (r < g) ? r : g
            if (b < mn)
                mn := b
            esSaturada := ((mx - mn) > 70 && mx > 90)
            esBrillante := (mx > 180)
            if (esSaturada || esBrillante) {
                cubo := (((px >> 19) & 31) << 10) | (((px >> 11) & 31) << 5) | ((px >> 3) & 31)
                abundante := (NumGet(hist, cubo * 4, "UInt") >= minCuenta)
                if (esSaturada && abundante) {
                    n1x := x
                    n1y := y
                    Break                ; nivel 1: no hay nada mejor mas abajo
                }
                if (esBrillante && abundante && n2x < 0) {
                    n2x := x
                    n2y := y
                }
                if (esSaturada && n3x < 0) {
                    n3x := x
                    n3y := y
                }
                if (esBrillante && n4x < 0) {
                    n4x := x
                    n4y := y
                }
            }
            x += 1
        }
        if (n1x >= 0)
            Break
        y += 1
    }
    DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", &bd)
    CerrarBitmap(pBitmap)
    if (n1x >= 0) {
        fx := n1x
        fy := n1y
    } else if (n2x >= 0) {
        fx := n2x
        fy := n2y
    } else if (n3x >= 0) {
        fx := n3x
        fy := n3y
    } else if (n4x >= 0) {
        fx := n4x
        fy := n4y
    }
    return true
}

; Recorta un rectangulo de un PNG y lo guarda en otro PNG, todo con
; GDI+ nativo. Devuelve true si se guardo.
; GdipSaveImageToFile no sobreescribe de forma fiable, asi que borra el
; destino antes.
RecortarPNG(rutaIn, rutaOut, x, y, w, h) {
    if (w < 1 || h < 1)
        return false
    pBitmap := AbrirBitmap(rutaIn)
    if (!pBitmap)
        return false
    fmt := 0
    DllCall("gdiplus\GdipGetImagePixelFormat", "Ptr", pBitmap, "IntP", fmt)
    ; los formatos indexados no se pueden clonar tal cual: pasa a 32bppARGB
    if (!fmt || (fmt & 0x00010000))
        fmt := 0x26200A
    pCrop := 0
    est := DllCall("gdiplus\GdipCloneBitmapAreaI", "Int", x, "Int", y, "Int", w, "Int", h, "Int", fmt, "Ptr", pBitmap, "PtrP", pCrop)
    ok := false
    if (est = 0 && pCrop) {
        FileDelete, %rutaOut%
        ok := (DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pCrop, "WStr", rutaOut, "Ptr", ClsidPNG(), "Ptr", 0) = 0)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pCrop)
    }
    CerrarBitmap(pBitmap)
    return ok
}

; ------------------------------------------------------------
;  Geometria del quiz de banderas
; ------------------------------------------------------------

; Reproduce el cast [int] de PowerShell: redondea al entero mas cercano
; y, en el empate exacto de .5, al PAR (banker's rounding).
; VERIFICADO contra powershell.exe:
;   [int]13.6 = 14   [int]235.5 = 236   [int]511.5 = 512
;   [int]222.5 = 222 [int]364.5 = 364   [int]223.5 = 224
; Round() de AHK NO vale: redondea el .5 siempre hacia arriba y daria
; fy=223 y centro=365 donde el .ps1 daba 222 y 364. Solo para valores
; positivos, que es lo unico que produce MedirSlotsQuiz.
RedondearPS(v) {
    ent := Floor(v)
    frac := v - ent
    if (frac > 0.5)
        return ent + 1
    if (frac < 0.5)
        return ent
    return (Mod(ent, 2) = 0) ? ent : ent + 1
}

; Mide la fila de banderas dentro de una captura del panel del quiz.
; Traduccion nativa del antiguo tools\medir_slots.ps1, YA BORRADO (no lo
; busques). Aquella version en PowerShell tardaba ~1268 ms; esta ~200 ms
; medidos, que no es "unos pocos ms".
;
; Logica, identica al .ps1:
;   1. cuenta pixeles brillantes (max canal > 150) por fila
;   2. el tramo contiguo mas largo de filas con mas de 200 brillantes es
;      la banda de banderas; fy es su centro
;   3. dentro de la banda cuenta brillantes por columna y agrupa las
;      columnas que pasan de mejorLen * 0.4; cada grupo de mas de 30 px
;      de ancho aporta su centro a xs
;
; OJO: el cast [int] de PowerShell REDONDEA, no trunca ([int]235.5 = 236),
; y ademas resuelve el empate .5 hacia el PAR. Los tres sitios donde el
; .ps1 hace [int] usan aqui RedondearPS(), ni '//' ni Round(): el
; _geo.ini regenerado tiene que salir identico al que ya existe.
;
; 'xs' es un array ya creado que se vacia y se rellena. Devuelve true si
; salieron 3 o mas grupos.
MedirSlotsQuiz(ruta, ByRef fy, xs) {
    fy := 0
    While (xs.Length() > 0)
        xs.Pop()
    pBitmap := AbrirBitmap(ruta)
    if (!pBitmap)
        return false
    w := 0
    h := 0
    DllCall("gdiplus\GdipGetImageWidth", "Ptr", pBitmap, "UIntP", w)
    DllCall("gdiplus\GdipGetImageHeight", "Ptr", pBitmap, "UIntP", h)
    if (w < 1 || h < 1) {
        CerrarBitmap(pBitmap)
        return false
    }
    VarSetCapacity(rect, 16, 0)
    NumPut(0, rect, 0, "Int")
    NumPut(0, rect, 4, "Int")
    NumPut(w, rect, 8, "Int")
    NumPut(h, rect, 12, "Int")
    VarSetCapacity(bd, 32, 0)
    if (DllCall("gdiplus\GdipBitmapLockBits", "Ptr", pBitmap, "Ptr", &rect, "UInt", 1, "Int", 0x26200A, "Ptr", &bd) != 0) {
        CerrarBitmap(pBitmap)
        return false
    }
    stride := NumGet(bd, 8, "Int")
    scan0 := NumGet(bd, 16, "Ptr")

    ; --- 1) brillantes por fila ---
    VarSetCapacity(filas, h * 4, 0)
    y := 0
    While (y < h) {
        fila := scan0 + y * stride
        n := 0
        x := 0
        While (x < w) {
            px := NumGet(fila + 0, x * 4, "UInt")   ; BGRA
            b := px & 0xFF
            g := (px >> 8) & 0xFF
            r := (px >> 16) & 0xFF
            mx := (r > g) ? r : g
            if (b > mx)
                mx := b
            if (mx > 150)
                n += 1
            x += 1
        }
        NumPut(n, filas, y * 4, "UInt")
        y += 1
    }

    ; --- 2) tramo contiguo mas largo de filas brillantes ---
    mejorIni := -1
    mejorLen := 0
    runIni := -1
    y := 0
    While (y < h) {
        if (NumGet(filas, y * 4, "UInt") > 200) {
            if (runIni < 0)
                runIni := y
        } else {
            if (runIni >= 0) {
                largo := y - runIni
                if (largo > mejorLen) {
                    mejorLen := largo
                    mejorIni := runIni
                }
                runIni := -1
            }
        }
        y += 1
    }
    if (runIni >= 0) {
        largo := h - runIni
        if (largo > mejorLen) {
            mejorLen := largo
            mejorIni := runIni
        }
    }
    if (mejorIni < 0 || mejorLen < 1) {
        DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", &bd)
        CerrarBitmap(pBitmap)
        return false
    }
    y1 := mejorIni
    y2 := mejorIni + mejorLen - 1
    fy := RedondearPS((y1 + y2) / 2)

    ; --- 3) brillantes por columna dentro de la banda ---
    VarSetCapacity(cols, w * 4, 0)
    x := 0
    While (x < w) {
        n := 0
        y := y1
        While (y <= y2) {
            px := NumGet(scan0 + y * stride + 0, x * 4, "UInt")
            b := px & 0xFF
            g := (px >> 8) & 0xFF
            r := (px >> 16) & 0xFF
            mx := (r > g) ? r : g
            if (b > mx)
                mx := b
            if (mx > 150)
                n += 1
            y += 1
        }
        NumPut(n, cols, x * 4, "UInt")
        x += 1
    }
    DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", &bd)
    CerrarBitmap(pBitmap)

    ; --- 4) grupos de columnas -> centros ---
    umbral := RedondearPS(mejorLen * 0.4)
    gIni := -1
    x := 0
    While (x < w) {
        if (NumGet(cols, x * 4, "UInt") > umbral) {
            if (gIni < 0)
                gIni := x
        } else {
            if (gIni >= 0) {
                gLen := x - gIni
                if (gLen > 30)
                    xs.Push(RedondearPS((gIni + x - 1) / 2))
                gIni := -1
            }
        }
        x += 1
    }
    if (gIni >= 0) {
        gLen := w - gIni
        if (gLen > 30)
            xs.Push(RedondearPS((gIni + w - 1) / 2))
    }
    return (xs.Length() >= 3)
}
