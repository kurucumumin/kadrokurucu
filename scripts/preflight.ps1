$ErrorActionPreference = 'Stop'

function Invoke-FlutterStep {
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )

    Write-Host "== $Title ==" -ForegroundColor Cyan
    & flutter @Arguments
    if ($LASTEXITCODE -ne 0) {
        Write-Host "HATA: '$Title' basarisiz oldu. Exit code: $LASTEXITCODE" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Write-Host '== KadroKurucu v2.8.6 preflight ==' -ForegroundColor Cyan
Invoke-FlutterStep -Title 'flutter clean' -Arguments @('clean')
Invoke-FlutterStep -Title 'flutter pub get' -Arguments @('pub','get')
Invoke-FlutterStep -Title 'flutter analyze' -Arguments @('analyze')
Invoke-FlutterStep -Title 'flutter test' -Arguments @('test')
Write-Host 'Preflight basarili: analyze ve test temiz.' -ForegroundColor Green
