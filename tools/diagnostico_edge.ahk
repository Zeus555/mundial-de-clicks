; Diagnostico: muestra todos los titulos de ventanas de Edge
#NoEnv
#SingleInstance Force

titulos := ""
WinGet, edgeList, List, ahk_exe msedge.exe
Loop, %edgeList% {
    hwnd := edgeList%A_Index%
    WinGetTitle, title, ahk_id %hwnd%
    if (title != "")
        titulos .= "[" A_Index "] " title "`n"
}

if (titulos = "")
    titulos := "(No se encontraron ventanas de msedge.exe)`n`nIntenta con 'MicrosoftEdge.exe' o revisa el Administrador de Tareas."

MsgBox, 64, Titulos de Edge encontrados, %titulos%
ExitApp
