; ============================================================
;  Grabador de demo (nativo, GDI+)
;  Captura la pantalla a resolucion nativa y la reduce a 'anchoSalida'
;  (por defecto 1080p) en frames PNG numerados, sin la pixelacion de un
;  grabador comun. Luego se ensamblan con ffmpeg en demo.mp4 y demo.gif.
;
;  Uso: ejecuta este script JUNTO con click_suiza.ahk.
;   F7  -> empieza / detiene la grabacion
;   F6  -> sale y escribe demo_frames\montar.bat (-> demo.mp4 + demo.gif)
;
;  ------------------------------------------------------------
;  ATENCION 1 - por que F6 y no ESC
;  click_suiza.ahk ya usa $Escape:: para salir, y dos scripts no pueden
;  compartir el mismo hotkey: los hooks de teclado (WH_KEYBOARD_LL) se
;  encadenan del mas reciente al mas antiguo, y un hotkey con $ y sin ~
;  SUPRIME la tecla. El script arrancado en segundo lugar se comeria el
;  ESC y el otro no lo veria nunca. Por eso este grabador sale con F6,
;  que esta libre en click_suiza.ahk (usa F8, F9, F10, F11, F12, Escape
;  y Ctrl+Alt+Escape).
;
;  ATENCION 2 - el panel de log tiene que ser VISIBLE para la captura
;  click_suiza.ahk puede esconder su panel de log de las capturas de
;  pantalla con SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE). Aqui se
;  captura con StretchBlt del DC del escritorio, asi que esa opcion
;  BORRARIA el panel tambien del video, y el panel es un elemento
;  deliberado de la demo. Antes de grabar pon en click_suiza.ahk (o en
;  config.ini):
;        panelInvisibleParaCaptura := false
;  ------------------------------------------------------------
;
;  Requiere ffmpeg en el PATH para montar el video y el GIF (los llama
;  demo_frames\montar.bat).
; ============================================================

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
#Persistent
SetBatchLines, -1

; --- Config ---
anchoSalida := 1920          ; ancho del frame de salida (alto por proporcion del area capturada)
intervaloMs := 120           ; ms entre frames (~8 fps)
anchoGif := 960              ; ancho del GIF: menor que el del video a proposito (el GIF
                             ; es lo que renderiza el README y es el fichero que mas pesa)
fpsGif := 10                 ; fps del GIF (cada frame de un GIF es una imagen entera, asi que
                             ; conviene bajarlos). Se recorta al fps de captura: pedir mas del
                             ; que hay solo duplicaria frames y engordaria el fichero.
; -------------

; Region capturada = area de trabajo del monitor: excluye la barra de tareas de Windows.
SysGet, waMon, MonitorWorkArea      ; -> waMonLeft/Top/Right/Bottom (pixeles fisicos)
capX := waMonLeft
capY := waMonTop
capW := waMonRight - waMonLeft
capH := waMonBottom - waMonTop

altoSalida := Round(anchoSalida * capH / capW)
if (Mod(altoSalida, 2) != 0)
    altoSalida += 1                 ; alto par (requisito de libx264 yuv420p)
fps := Round(1000 / intervaloMs)
if (fps < 1)
    fps := 1        ; suelo obligatorio: con intervaloMs > 2000 el Round da 0 y
                    ; montar.bat emitiria "-framerate 0" y "fps=0", que ffmpeg
                    ; rechaza. Mejor grabar a 1 fps que escribir un .bat roto.
faseFile := A_Temp . "\click_suiza_fase.txt"   ; fase actual que escribe click_suiza.ahk

SplitPath, A_ScriptDir, , parentDir
dirFrames := parentDir . "\demo_frames"

; GDI+: arranque y CLSID del encoder PNG salen de lib\gdi.ahk (ver el
; #Include del final), que es el mismo modulo que usa click_suiza.ahk.
if (!IniciarGdiPlus()) {
    MsgBox, 16, Grabador demo, No se pudo arrancar GDI+. El grabador se cierra.
    ExitApp
}

grabando := false
nframe := 0

Menu, Tray, Tip, Grabador demo (F7 grabar/parar`, F6 salir)
Tip("Grabador listo (" . anchoSalida . "x" . altoSalida . " @ ~" . fps . " fps)`nF7 = grabar/parar   F6 = salir")
return

$F7::
    grabando := !grabando
    if (grabando) {
        if (!FileExist(dirFrames))
            FileCreateDir, %dirFrames%
        ; limpiar frames anteriores
        FileDelete, %dirFrames%\frame_*.png
        nframe := 0
        EscribirMontarBat()          ; el .bat queda listo desde el inicio
        SetTimer, CapturarTick, %intervaloMs%
        Tip("[REC] GRABANDO...  F7 = parar")
    } else {
        SetTimer, CapturarTick, Off
        EscribirMontarBat()          ; asegura el .bat al detener (no solo al salir con F6)
        Tip("Grabacion detenida: " . nframe . " frames.`ndemo_frames\montar.bat listo (mp4 + gif).`nF7 = grabar de nuevo   F6 = salir")
    }
return

CapturarTick:
    nframe++
    faseTxt := ""
    if (FileExist(faseFile)) {
        FileRead, faseTxt, %faseFile%
        faseTxt := Trim(faseTxt, " `t`r`n")
    }
    archivo := dirFrames . "\frame_" . Format("{:05}", nframe) . ".png"
    CapturarFrameEscalado(anchoSalida, altoSalida, archivo, faseTxt)
    if (Mod(nframe, 10) = 0)
        Tip("[REC] GRABANDO...  " . nframe . " frames   F7 = parar")
return

; F6 (NO Escape: ese hotkey es de click_suiza.ahk, ver cabecera)
$F6::
    SetTimer, CapturarTick, Off
    if (nframe > 0)
        EscribirMontarBat()
    ToolTip
    if (nframe > 0)
        MsgBox, 64, Grabacion lista,
            (LTrim
            %nframe% frames en:
            %dirFrames%

            Para crear el video y el GIF ejecuta:
            %dirFrames%\montar.bat
            (requiere ffmpeg en el PATH -> genera demo.mp4 y demo.gif)
            )
    ; GDI+ se cierra AQUI, despues del MsgBox, no antes: el MsgBox bloquea
    ; este hilo pero F7 sigue armado, y con GDI+ ya apagado el
    ; GdipCreateBitmapFromHBITMAP de CapturarFrameEscalado devolveria 0. La
    ; nueva grabacion iria contando frames en el tooltip sin escribir ni uno.
    CerrarGdiPlus()
    ExitApp

; Captura la pantalla completa reducida a outW x outH (StretchBlt HALFTONE)
; y le superpone el rotulo de la fase actual antes de guardar.
; El StretchBlt con HALFTONE y el rotulo son propios de este grabador y no
; estan en lib\gdi.ahk; de alli solo se usan el arranque de GDI+ y el CLSID.
CapturarFrameEscalado(outW, outH, archivo, texto) {
    global capX, capY, capW, capH
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", outW, "Int", outH, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    DllCall("SetStretchBltMode", "Ptr", hdcMem, "Int", 4)  ; HALFTONE
    DllCall("SetBrushOrgEx", "Ptr", hdcMem, "Int", 0, "Int", 0, "Ptr", 0)
    DllCall("StretchBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", outW, "Int", outH
        , "Ptr", hdcScreen, "Int", capX, "Int", capY, "Int", capW, "Int", capH
        , "UInt", 0x00CC0020)
    DibujarRotulo(hdcMem, texto)
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    pBitmap := 0
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "PtrP", pBitmap)
    if (pBitmap) {
        ; Mismo cuidado que GuardarZonaPNG y RecortarPNG en lib\gdi.ahk:
        ; GdipSaveImageToFile no sobreescribe de forma fiable. Al empezar a
        ; grabar se borran los frame_*.png, pero ese borrado falla en silencio
        ; sobre un fichero bloqueado (visor de imagenes abierto, ffmpeg
        ; leyendolos) y entonces se colaria un frame de la toma anterior en
        ; medio del video.
        FileDelete, %archivo%
        DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBitmap, "WStr", archivo, "Ptr", ClsidPNG(), "Ptr", 0)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    }
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
}

; Dibuja el rotulo de la fase (caja oscura con borde verde y texto blanco)
; en la esquina superior izquierda del frame.
DibujarRotulo(hdc, texto) {
    if (texto = "")
        return
    hFont := DllCall("gdi32\CreateFontW", "Int", 36, "Int", 0, "Int", 0, "Int", 0
        , "Int", 700, "UInt", 0, "UInt", 0, "UInt", 0
        , "UInt", 1, "UInt", 0, "UInt", 0, "UInt", 4, "UInt", 0, "WStr", "Segoe UI", "Ptr")
    oFont := DllCall("SelectObject", "Ptr", hdc, "Ptr", hFont, "Ptr")
    VarSetCapacity(sz, 8, 0)
    DllCall("gdi32\GetTextExtentPoint32W", "Ptr", hdc, "WStr", texto, "Int", StrLen(texto), "Ptr", &sz)
    tw := NumGet(sz, 0, "Int")
    th := NumGet(sz, 4, "Int")
    padX := 24
    padY := 14
    bx := 44
    by := 150          ; bajo el chrome del navegador (pestanas + barra de direcciones)
    VarSetCapacity(rc, 16, 0)
    NumPut(bx, rc, 0, "Int")
    NumPut(by, rc, 4, "Int")
    NumPut(bx + tw + padX * 2, rc, 8, "Int")
    NumPut(by + th + padY * 2, rc, 12, "Int")
    brush := DllCall("gdi32\CreateSolidBrush", "UInt", 0x000D0A06, "Ptr")   ; fondo casi negro (BGR)
    DllCall("user32\FillRect", "Ptr", hdc, "Ptr", &rc, "Ptr", brush)
    DllCall("DeleteObject", "Ptr", brush)
    borde := DllCall("gdi32\CreateSolidBrush", "UInt", 0x004ADE80, "Ptr")   ; verde neon (BGR)
    DllCall("user32\FrameRect", "Ptr", hdc, "Ptr", &rc, "Ptr", borde)
    DllCall("DeleteObject", "Ptr", borde)
    DllCall("gdi32\SetBkMode", "Ptr", hdc, "Int", 1)   ; TRANSPARENT
    DllCall("gdi32\SetTextColor", "Ptr", hdc, "UInt", 0x00FFFFFF)   ; blanco
    DllCall("gdi32\TextOutW", "Ptr", hdc, "Int", bx + padX, "Int", by + padY, "WStr", texto, "Int", StrLen(texto))
    DllCall("SelectObject", "Ptr", hdc, "Ptr", oFont)
    DllCall("DeleteObject", "Ptr", hFont)
}

; Escribe demo_frames\montar.bat, que ensambla los frames en DOS ficheros:
;   demo.mp4  H.264 a resolucion completa (el video "de verdad")
;   demo.gif  reducido a 'anchoGif' y 'fpsGif' (es lo que renderiza el README
;             y el fichero que mas hace crecer el repo, asi que se genera bien
;             desde el principio)
;
; El GIF sale de la receta canonica de ffmpeg en dos pasadas: palettegen
; calcula una paleta optima de 256 colores para ESTE video y paletteuse la
; aplica. Una sola pasada usaria la paleta generica de ffmpeg y el resultado
; saldria con bandas de color y, ademas, mas pesado.
EscribirMontarBat() {
    global dirFrames, fps, anchoSalida, anchoGif, fpsGif
    bat := dirFrames . "\montar.bat"
    FileDelete, %bat%
    entrada := "-framerate " . fps . " -i frame_%%05d.png"
    ; nunca por encima del fps de captura (Min() no existe en AHK v1.1)
    fpsG := (fpsGif < fps) ? fpsGif : fps
    ; filtro comun a las dos pasadas del GIF: baja fps y escala con lanczos
    filtroGif := "fps=" . fpsG . ",scale=" . anchoGif . ":-1:flags=lanczos"
    ; OJO: 'if errorlevel 1' NO vale como comprobacion. ffmpeg devuelve codigos
    ; AVERROR NEGATIVOS en varios fallos (p.ej. -2 = ENOENT si no hay frames), y
    ; 'if errorlevel N' significa ">= N", asi que un -2 se colaria como exito.
    ; VERIFICADO: con la carpeta vacia el .bat seguia hasta el "Listo" final.
    chk := "if not ""%errorlevel%""==""0"" goto error`r`n"
    txt := "@echo off`r`n"
    txt .= "cd /d ""%~dp0""`r`n"
    txt .= "if not exist frame_00001.png goto nohay`r`n"
    txt .= "`r`n"
    txt .= "echo [1/3] demo.mp4 (H.264, " . anchoSalida . " px, " . fps . " fps)...`r`n"
    txt .= "ffmpeg -y " . entrada . " -c:v libx264 -pix_fmt yuv420p -crf 18 -vf ""scale=" . anchoSalida . ":-2"" demo.mp4`r`n"
    txt .= chk
    txt .= "`r`n"
    txt .= "echo [2/3] paleta del GIF...`r`n"
    ; '-update 1 -frames:v 1': palettegen emite UNA imagen de 16x16 (256 colores)
    ; y sin esto ffmpeg avisa de que el nombre de salida no es un patron de secuencia
    txt .= "ffmpeg -y " . entrada . " -vf """ . filtroGif . ",palettegen=stats_mode=diff"" -update 1 -frames:v 1 paleta.png`r`n"
    txt .= chk
    txt .= "`r`n"
    txt .= "echo [3/3] demo.gif (" . anchoGif . " px, " . fpsG . " fps)...`r`n"
    txt .= "ffmpeg -y " . entrada . " -i paleta.png -lavfi """ . filtroGif . "[v];[v][1:v]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"" -loop 0 demo.gif`r`n"
    txt .= chk
    txt .= "if exist paleta.png del paleta.png`r`n"
    txt .= "`r`n"
    txt .= "echo.`r`n"
    txt .= "echo Listo. Ficheros generados:`r`n"
    txt .= "echo    %~dp0demo.mp4    (" . anchoSalida . " px, " . fps . " fps)`r`n"
    txt .= "echo    %~dp0demo.gif    (" . anchoGif . " px, " . fpsG . " fps)`r`n"
    txt .= "echo.`r`n"
    ; demo_frames\ esta en .gitignore, asi que lo que sale aqui NO se publica
    ; solo: hay que copiarlo a docs\ (en MINUSCULA, que es como esta en el repo).
    txt .= "echo Esta carpeta esta en .gitignore: copia los dos ficheros a docs\ para`r`n"
    txt .= "echo publicarlos (docs\demo.gif es el que muestra el README).`r`n"
    txt .= "echo.`r`n"
    txt .= "pause`r`n"
    txt .= "exit /b 0`r`n"
    txt .= "`r`n"
    txt .= ":nohay`r`n"
    txt .= "echo.`r`n"
    txt .= "echo No hay frames en esta carpeta. Graba primero con tools\grabar_demo.ahk (F7).`r`n"
    txt .= "pause`r`n"
    txt .= "exit /b 1`r`n"
    txt .= "`r`n"
    ; el echo del codigo va PRIMERO: cualquier comando previo (incluso 'echo.')
    ; pisaria %errorlevel% con un 0 y perderiamos el codigo de ffmpeg
    txt .= ":error`r`n"
    txt .= "echo ERROR: fallo ffmpeg (codigo %errorlevel%). Comprueba que ffmpeg esta en el PATH.`r`n"
    txt .= "if exist paleta.png del paleta.png`r`n"
    txt .= "pause`r`n"
    txt .= "exit /b 1`r`n"
    FileAppend, %txt%, %bat%
}

Tip(msg) {
    ToolTip, %msg%, 200, 520      ; bajo el rotulo, en la zona negra (no tapa pestana ni barra)
}

; ------------------------------------------------------------
;  Modulo compartido con click_suiza.ahk
;  lib\gdi.ahk contiene SOLO funciones (sin seccion auto-ejecutable y sin
;  globales propias), asi que se puede incluir tal cual desde aqui. De el
;  se usan IniciarGdiPlus(), CerrarGdiPlus() y ClsidPNG(); ninguna de esas
;  funciones llama a Log(), asi que no hace falta un Log() local.
; ------------------------------------------------------------
#Include %A_ScriptDir%\..\lib\gdi.ahk
