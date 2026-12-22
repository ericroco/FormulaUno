$ErrorActionPreference = "Stop"
$projectRoot = Split-Path $PSScriptRoot -Parent
$backendDirectory = Join-Path $projectRoot "backend"
$mobileDirectory = Join-Path $projectRoot "mobile"

function Invoke-Step {
    param(
        [string]$Name,
        [string]$Directory,
        [string]$Command,
        [string[]]$Arguments
    )
    Write-Host ""
    Write-Host "== $Name" -ForegroundColor Cyan
    Push-Location $Directory
    try {
        & $Command @Arguments
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FALLA: $Name (exit $LASTEXITCODE)" -ForegroundColor Red
            exit 1
        }
    } finally {
        Pop-Location
    }
}

Invoke-Step -Name "cargo fmt" -Directory $backendDirectory -Command "cargo" -Arguments @("fmt", "--check")
Invoke-Step -Name "cargo clippy" -Directory $backendDirectory -Command "cargo" -Arguments @("clippy", "--all-targets", "--", "-D", "warnings")
Invoke-Step -Name "cargo test" -Directory $backendDirectory -Command "cargo" -Arguments @("test")
Invoke-Step -Name "flutter analyze" -Directory $mobileDirectory -Command "flutter" -Arguments @("analyze")
Invoke-Step -Name "flutter test" -Directory $mobileDirectory -Command "flutter" -Arguments @("test")

Write-Host ""
Write-Host "Todo OK" -ForegroundColor Green
