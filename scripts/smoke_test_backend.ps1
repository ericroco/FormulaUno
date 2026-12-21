param(
    [string]$BaseUrl = "http://127.0.0.1:8080"
)

$ErrorActionPreference = "Stop"
$fixturesDirectory = Join-Path $PSScriptRoot "fixtures"
$utf8WithoutBom = New-Object System.Text.UTF8Encoding $false
$script:failures = 0

function Invoke-Api {
    param(
        [string]$Method,
        [string]$Path,
        [string]$Body
    )
    $responseFile = [System.IO.Path]::GetTempFileName()
    $arguments = @("-s", "-o", $responseFile, "-w", "%{http_code}", "-X", $Method)
    $bodyFile = $null
    if ($Body) {
        $bodyFile = [System.IO.Path]::GetTempFileName()
        [System.IO.File]::WriteAllText($bodyFile, $Body, $utf8WithoutBom)
        $arguments += @("-H", "Content-Type: application/json", "--data-binary", "@$bodyFile")
    }
    $statusText = & curl.exe @arguments "$BaseUrl$Path"
    if ($LASTEXITCODE -ne 0) {
        throw "curl.exe no pudo conectar con $BaseUrl$Path (código $LASTEXITCODE). ¿Está levantado docker compose?"
    }
    $rawBody = [System.IO.File]::ReadAllText($responseFile, [System.Text.Encoding]::UTF8)
    Remove-Item $responseFile -Force
    if ($bodyFile) { Remove-Item $bodyFile -Force }
    $parsed = $null
    if ($rawBody) { $parsed = $rawBody | ConvertFrom-Json }
    return [pscustomobject]@{ Status = [int]$statusText; Body = $parsed }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Label)
    if ("$Expected" -eq "$Actual") {
        Write-Host "  OK    $Label" -ForegroundColor Green
    } else {
        Write-Host "  FALLA $Label (esperado: $Expected, obtenido: $Actual)" -ForegroundColor Red
        $script:failures++
    }
}

function New-LapBody {
    param([string]$LapId, [int]$LapMs)
    $template = [System.IO.File]::ReadAllText((Join-Path $fixturesDirectory "vuelta.template.json"), [System.Text.Encoding]::UTF8)
    return $template.Replace("__LAP_ID__", $LapId).Replace("__LAP_MS__", "$LapMs")
}

$lapId = [guid]::NewGuid().ToString()
Write-Host "Smoke test del backend en $BaseUrl"

Write-Host "1. GET /health"
$health = Invoke-Api -Method GET -Path "/health"
Assert-Equal 200 $health.Status "status 200"
Assert-Equal "ok" $health.Body.data.status "data.status = ok"

Write-Host "2. POST /laps con vuelta nueva"
$created = Invoke-Api -Method POST -Path "/laps" -Body (New-LapBody -LapId $lapId -LapMs 78532)
Assert-Equal 201 $created.Status "status 201"
Assert-Equal "created" $created.Body.data.outcome "outcome = created"

Write-Host "3. POST /laps reintento idéntico (idempotencia)"
$retried = Invoke-Api -Method POST -Path "/laps" -Body (New-LapBody -LapId $lapId -LapMs 78532)
Assert-Equal 200 $retried.Status "status 200"
Assert-Equal "already_registered" $retried.Body.data.outcome "outcome = already_registered"

Write-Host "4. POST /laps mismo UUID con otro tiempo"
$conflict = Invoke-Api -Method POST -Path "/laps" -Body (New-LapBody -LapId $lapId -LapMs 79000)
Assert-Equal 409 $conflict.Status "status 409"
Assert-Equal "lap_id_conflict" $conflict.Body.error.code "error.code = lap_id_conflict"

Write-Host "5. POST /laps con 35000 ms (regla anti-trampa)"
$tooFast = Invoke-Api -Method POST -Path "/laps" -Body (New-LapBody -LapId ([guid]::NewGuid().ToString()) -LapMs 35000)
Assert-Equal 422 $tooFast.Status "status 422"
Assert-Equal "lap_ms_below_minimum" $tooFast.Body.error.code "error.code = lap_ms_below_minimum"

Write-Host "6. POST /sync/batch con lote mixto"
$batchTemplate = [System.IO.File]::ReadAllText((Join-Path $fixturesDirectory "lote_mixto.template.json"), [System.Text.Encoding]::UTF8)
$batchBody = $batchTemplate.Replace("__ID_NUEVA__", [guid]::NewGuid().ToString()).Replace("__ID_DUPLICADA__", $lapId).Replace("__ID_RECHAZADA__", [guid]::NewGuid().ToString())
$batch = Invoke-Api -Method POST -Path "/sync/batch" -Body $batchBody
Assert-Equal 200 $batch.Status "status 200"
Assert-Equal 1 $batch.Body.data.summary.accepted "1 aceptada"
Assert-Equal 1 $batch.Body.data.summary.duplicate "1 duplicada"
Assert-Equal 1 $batch.Body.data.summary.rejected "1 rechazada"

Write-Host "7. GET /leaderboard y cursor incremental"
$board = Invoke-Api -Method GET -Path "/leaderboard?track_id=valle-andino"
Assert-Equal 200 $board.Status "status 200"
Assert-Equal $true $board.Body.data.changed "changed = true"
Assert-Equal 25 $board.Body.data.entries[0].points "el primero suma 25 puntos"
$cursor = [uri]::EscapeDataString($board.Body.data.cursor)
$unchanged = Invoke-Api -Method GET -Path "/leaderboard?track_id=valle-andino&updated_after=$cursor"
Assert-Equal 200 $unchanged.Status "status 200"
Assert-Equal $false $unchanged.Body.data.changed "changed = false con el cursor vigente"

Write-Host "8. GET /leaderboard con circuito inexistente"
$missing = Invoke-Api -Method GET -Path "/leaderboard?track_id=pista-fantasma"
Assert-Equal 404 $missing.Status "status 404"

if ($script:failures -gt 0) {
    Write-Host "Smoke test con $($script:failures) falla(s)" -ForegroundColor Red
    exit 1
}
Write-Host "Smoke test completo: todo OK" -ForegroundColor Green
