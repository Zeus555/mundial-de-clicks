param([string]$src, [string]$info)
Add-Type -AssemblyName System.Drawing
$b = New-Object System.Drawing.Bitmap($src)
$w = $b.Width
$h = $b.Height

# filas con muchos pixeles brillantes
$rowCount = New-Object int[] $h
for ($y = 0; $y -lt $h; $y++) {
    $n = 0
    for ($x = 0; $x -lt $w; $x++) {
        $c = $b.GetPixel($x, $y)
        $m = [Math]::Max([int]$c.R, [Math]::Max([int]$c.G, [int]$c.B))
        if ($m -gt 150) { $n++ }
    }
    $rowCount[$y] = $n
}

# tramo contiguo mas alto de filas brillantes = fila de banderas
$mejorIni = -1
$mejorLen = 0
$runIni = -1
for ($y = 0; $y -lt $h; $y++) {
    if ($rowCount[$y] -gt 200) {
        if ($runIni -lt 0) { $runIni = $y }
    } else {
        if ($runIni -ge 0) {
            $len = $y - $runIni
            if ($len -gt $mejorLen) { $mejorLen = $len; $mejorIni = $runIni }
            $runIni = -1
        }
    }
}
if ($runIni -ge 0) {
    $len = $h - $runIni
    if ($len -gt $mejorLen) { $mejorLen = $len; $mejorIni = $runIni }
}
$y1 = $mejorIni
$y2 = $mejorIni + $mejorLen - 1
$fy = [int](($y1 + $y2) / 2)

# columnas brillantes dentro de la banda -> 3 grupos (banderas)
$colCount = New-Object int[] $w
for ($x = 0; $x -lt $w; $x++) {
    $n = 0
    for ($y = $y1; $y -le $y2; $y++) {
        $c = $b.GetPixel($x, $y)
        $m = [Math]::Max([int]$c.R, [Math]::Max([int]$c.G, [int]$c.B))
        if ($m -gt 150) { $n++ }
    }
    $colCount[$x] = $n
}
$b.Dispose()

$umbral = [int]($mejorLen * 0.4)
$centros = New-Object System.Collections.ArrayList
$gIni = -1
for ($x = 0; $x -lt $w; $x++) {
    if ($colCount[$x] -gt $umbral) {
        if ($gIni -lt 0) { $gIni = $x }
    } else {
        if ($gIni -ge 0) {
            $gLen = $x - $gIni
            if ($gLen -gt 30) { [void]$centros.Add([int](($gIni + $x - 1) / 2)) }
            $gIni = -1
        }
    }
}
if ($gIni -ge 0) {
    $gLen = $w - $gIni
    if ($gLen -gt 30) { [void]$centros.Add([int](($gIni + $w - 1) / 2)) }
}

# salida: fy, luego los centros x (uno por linea); primera linea = cuantos
$lineas = New-Object System.Collections.ArrayList
[void]$lineas.Add($centros.Count)
[void]$lineas.Add($fy)
foreach ($cx in $centros) { [void]$lineas.Add($cx) }
Set-Content -Path $info -Value ($lineas -join "`r`n") -Encoding ascii
Write-Output ("banda y=" + $y1 + ".." + $y2 + " fy=" + $fy + " grupos=" + $centros.Count + " centros=" + ($centros -join ","))
