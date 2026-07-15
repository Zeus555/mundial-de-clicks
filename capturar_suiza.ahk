; ============================================================
;  Capturador de imagenes de referencia
;  1 = Boton Suiza                    -> images\suiza_btn.png
;  2 = Porteria del PENALTI           -> images\penalti.png
;  3 = Card completo del reto banderas -> images\prueba_bandera.png
;  5 = Pantalla de BLOQUEO (opcional)  -> images\bloqueo.png
;
;  Captura con la ventana MAXIMIZADA (igual que corre el bot) y con
;  proceso DPI-aware, para que los pixeles coincidan con ImageSearch.
; ============================================================

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
SetWorkingDir, %A_ScriptDir%
CoordMode, Mouse, Screen

IfNotExist, %A_ScriptDir%\images
    FileCreateDir, %A_ScriptDir%\images

opciones := "1 = Boton SUIZA (bandera del boton de votar)`n"
opciones .= "2 = Porteria del PENALTI (recuadro completo con el guante)`n"
opciones .= "3 = Reto de banderas: CARD COMPLETO (encabezado + las 3 banderas)`n"
opciones .= "5 = Pantalla de BLOQUEO del sitio (opcional, si hubiera un mensaje)"

InputBox, modo, Capturar imagenes, %opciones%`n`nEscribe el numero de opcion:, , 480, 300
if (ErrorLevel || modo = "")
    ExitApp

if (modo = 1) {
    CapturarUna(A_ScriptDir . "\images\suiza_btn.png", "boton SUIZA completo")
} else if (modo = 2) {
    CapturarUna(A_ScriptDir . "\images\penalti.png", "recuadro COMPLETO de la porteria (con el guante)")
} else if (modo = 3) {
    CapturarUna(A_ScriptDir . "\images\prueba_bandera.png", "CARD COMPLETO del reto (desde el encabezado 'QUE SELECCION ES' hasta abajo de las 3 banderas)")
} else if (modo = 5) {
    CapturarUna(A_ScriptDir . "\images\bloqueo.png", "pantalla/mensaje de BLOQUEO (una zona fija y distintiva de ese estado)")
} else {
    MsgBox, 4144, Error, Opcion no valida: %modo%
}
ExitApp

; ------------------------------------------------------------
; Espera un click izquierdo o F8 y devuelve la posicion del mouse
; en ese momento (sin arrastre: no selecciona texto de la pagina).
EsperarMarca(ByRef mx, ByRef my) {
    Loop {
        if GetKeyState("LButton", "P") {
            MouseGetPos, mx, my
            KeyWait, LButton
            return
        }
        if GetKeyState("F8", "P") {
            MouseGetPos, mx, my
            KeyWait, F8
            return
        }
        Sleep, 15
    }
}

; ------------------------------------------------------------
; Captura la region marcada con dos puntos y la guarda en outFile.
; Devuelve true si se guardo bien.
CapturarUna(outFile, queEs) {
    MsgBox, 64, Capturar: %queEs%,
        (LTrim
        Vas a capturar: %queEs%

        1. Haz clic en OK
        2. Coloca el mouse en la esquina SUPERIOR-IZQUIERDA
           y haz UN CLICK (o presiona F8)
        3. Coloca el mouse en la esquina INFERIOR-DERECHA
           y haz OTRO CLICK (o presiona F8)

        TIP: usa F8 si el area es un boton clickeable,
        asi no activas nada en la pagina.
        )

    Sleep, 300
    EsperarMarca(x1, y1)
    Sleep, 150
    EsperarMarca(x2, y2)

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

    width  := x2 - x1
    height := y2 - y1

    if (width < 10 || height < 5) {
        MsgBox, 4144, Error, La seleccion es demasiado pequena. Intentalo de nuevo.
        return false
    }

    tmpFile := A_Temp . "\captura_tmp.png"
    psFile  := A_Temp . "\capturar_region.ps1"

    FileDelete, %tmpFile%
    FileDelete, %psFile%

    ps := "param([int]$x, [int]$y, [int]$w, [int]$h, [string]$out)`n"
    ps .= "Add-Type -MemberDefinition '[DllImport(""user32.dll"")] public static extern bool SetProcessDPIAware();' -Name U32 -Namespace Win`n"
    ps .= "[Win.U32]::SetProcessDPIAware() | Out-Null`n"
    ps .= "Add-Type -AssemblyName System.Drawing`n"
    ps .= "$b = New-Object System.Drawing.Bitmap($w, $h)`n"
    ps .= "$g = [System.Drawing.Graphics]::FromImage($b)`n"
    ps .= "$g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size($w, $h)))`n"
    ps .= "$b.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)`n"
    ps .= "$g.Dispose()`n"
    ps .= "$b.Dispose()`n"
    FileAppend, %ps%, %psFile%

    RunWait, powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%psFile%" -x %x1% -y %y1% -w %width% -h %height% -out "%tmpFile%",, Hide

    if FileExist(tmpFile) {
        FileMove, %tmpFile%, %outFile%, 1
        MsgBox, 64, Imagen capturada,
            (LTrim
            Guardada correctamente:
            %outFile%

            Region: X=%x1% Y=%y1%  Ancho=%width% Alto=%height%
            )
        return true
    }
    MsgBox, 4144, Error, No se pudo guardar la imagen.`nRevisa los permisos de la carpeta.
    return false
}
