; ============================================================
;  Grabador de demo (nativo, GDI+)
;  Captura la pantalla a resolucion nativa y la reduce a 'anchoSalida'
;  (por defecto 1080p) en frames PNG numerados, sin la pixelacion de un
;  grabador comun. Luego se ensamblan en un MP4 con ffmpeg.
;
;  Uso: ejecuta este script JUNTO con click_suiza.ahk.
;   F7  -> empieza / detiene la grabacion
;   ESC -> sale y escribe demo_frames\montar.bat (ffmpeg -> demo.mp4)
;
;  Requiere ffmpeg en el PATH para montar el video (montar.bat lo llama).
; ============================================================

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
#Persistent
SetBatchLines, -1

; --- Config ---
anchoSalida := 1920          ; ancho del frame de salida (alto por proporcion del area capturada)
intervaloMs := 120           ; ms entre frames (~8 fps)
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
faseFile := A_Temp . "\click_suiza_fase.txt"   ; fase actual que escribe click_suiza.ahk

SplitPath, A_ScriptDir, , parentDir
dirFrames := parentDir . "\demo_frames"

; GDI+
DllCall("LoadLibrary", "Str", "gdiplus")
VarSetCapacity(gdipSI, 16, 0)
NumPut(1, gdipSI, 0, "UInt")
gdipToken := 0
DllCall("gdiplus\GdiplusStartup", "PtrP", gdipToken, "Ptr", &gdipSI, "Ptr", 0)
; CLSID del encoder PNG (una sola vez)
VarSetCapacity(pngClsid, 16, 0)
DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", &pngClsid)

grabando := false
nframe := 0

Menu, Tray, Tip, Grabador demo (F7 grabar/parar`, ESC salir)
Tip("Grabador listo (" . anchoSalida . "x" . altoSalida . " @ ~" . fps . " fps)`nF7 = grabar/parar   ESC = salir")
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
        Tip("● GRABANDO...  F7 = parar")
    } else {
        SetTimer, CapturarTick, Off
        EscribirMontarBat()          ; asegura el .bat al detener (no solo en ESC)
        Tip("Grabacion detenida: " . nframe . " frames.`ndemo_frames\montar.bat listo.`nF7 = grabar de nuevo   ESC = salir")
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
        Tip("● GRABANDO...  " . nframe . " frames   F7 = parar")
return

$Escape::
    SetTimer, CapturarTick, Off
    if (nframe > 0)
        EscribirMontarBat()
    ToolTip
    if (nframe > 0)
        MsgBox, 64, Grabacion lista,
            (LTrim
            %nframe% frames en:
            %dirFrames%

            Para crear el video ejecuta:
            %dirFrames%\montar.bat
            (requiere ffmpeg en el PATH -> genera demo.mp4)
            )
    ExitApp

; Captura la pantalla completa reducida a outW x outH (StretchBlt HALFTONE)
; y le superpone el rotulo de la fase actual antes de guardar.
CapturarFrameEscalado(outW, outH, archivo, texto) {
    global pngClsid, capX, capY, capW, capH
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
        DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBitmap, "WStr", archivo, "Ptr", &pngClsid, "Ptr", 0)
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

; Escribe demo_frames\montar.bat con el comando ffmpeg (frames -> demo.mp4).
EscribirMontarBat() {
    global dirFrames, fps, anchoSalida
    bat := dirFrames . "\montar.bat"
    FileDelete, %bat%
    txt := "@echo off`r`n"
    txt .= "cd /d ""%~dp0""`r`n"
    txt .= "ffmpeg -y -framerate " . fps . " -i frame_%%05d.png -c:v libx264 -pix_fmt yuv420p -crf 18 -vf ""scale=" . anchoSalida . ":-2"" demo.mp4`r`n"
    txt .= "echo.`r`n"
    txt .= "echo Listo: demo.mp4`r`n"
    txt .= "pause`r`n"
    FileAppend, %txt%, %bat%
}

Tip(msg) {
    ToolTip, %msg%, 200, 520      ; bajo el rotulo, en la zona negra (no tapa pestana ni barra)
}
