; ============================================================
;  Seleccion de estrategia de rafaga (bandit epsilon-greedy)
;  Parte de click_suiza.ahk (ver #Include al final del script).
;  AutoHotkey v1.1 - solo funciones, sin seccion auto-ejecutable.
; ============================================================

; Indice de la estrategia con mejor puntaje (actividad/seg).
MejorIdx(scores) {
    mejor := 1
    Loop, % scores.Length()
        if (scores[A_Index] > scores[mejor])
            mejor := A_Index
    return mejor
}

; Elige la proxima estrategia: primero prueba cada una al menos una vez;
; luego epsilon-greedy (explora una al azar con prob. 'epsilon', si no
; explota la de mejor puntaje).
ElegirEstrategia(scores, veces, epsilon) {
    Loop, % veces.Length()
        if (veces[A_Index] = 0)
            return A_Index
    Random, r, 0.0, 1.0
    if (r < epsilon) {
        Random, k, 1, % veces.Length()
        return k
    }
    return MejorIdx(scores)
}

