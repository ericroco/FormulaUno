$ErrorActionPreference = "Stop"
$scriptPath = Join-Path $PSScriptRoot "generar_modelos.py"

function Find-Blender {
    $fromPath = Get-Command blender.exe -ErrorAction SilentlyContinue
    if ($fromPath) { return $fromPath.Source }
    $installRoot = Join-Path $env:ProgramFiles "Blender Foundation"
    if (Test-Path $installRoot) {
        $candidate = Get-ChildItem $installRoot -Directory |
            Sort-Object { [version]($_.Name -replace '[^0-9.]', '') } -Descending |
            ForEach-Object { Join-Path $_.FullName "blender.exe" } |
            Where-Object { Test-Path $_ } |
            Select-Object -First 1
        if ($candidate) { return $candidate }
    }
    throw "No se encontró blender.exe. Instálalo con: winget install BlenderFoundation.Blender"
}

$blender = Find-Blender
Write-Host "Usando $blender"
& $blender --background --factory-startup --python-exit-code 1 --python $scriptPath
if ($LASTEXITCODE -ne 0) {
    throw "Blender terminó con código $LASTEXITCODE"
}
