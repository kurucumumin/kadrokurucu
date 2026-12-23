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

Write-Host '== KadroKurucu v3.2.0 web release ==' -ForegroundColor Cyan

if (-not (Test-Path 'supabase.dev.json')) {
    Write-Host 'HATA: supabase.dev.json bulunamadi.' -ForegroundColor Red
    exit 2
}

Invoke-FlutterStep -Title 'flutter clean' -Arguments @('clean')
Invoke-FlutterStep -Title 'flutter pub get' -Arguments @('pub','get')
Invoke-FlutterStep -Title 'flutter analyze' -Arguments @('analyze','--no-fatal-infos','--no-fatal-warnings')
Invoke-FlutterStep -Title 'flutter test' -Arguments @('test')

$webHelp = (& flutter build web -h 2>&1 | Out-String)
$buildArgs = @('build','web','--release','--no-tree-shake-icons','--dart-define-from-file=supabase.dev.json')
if ($webHelp -match '--web-content-hash') {
    $buildArgs += '--web-content-hash'
    Write-Host 'Web content hashing aktif: eski JS/asset cache problemi engellenecek.' -ForegroundColor Green
} else {
    Write-Host 'Not: Flutter surumunde --web-content-hash yok; standart release build kullaniliyor.' -ForegroundColor Yellow
}
if ($webHelp -match '--pwa-strategy') {
    $buildArgs += '--pwa-strategy=none'
}
Invoke-FlutterStep -Title 'flutter build web --release' -Arguments $buildArgs
$meta = Get-Content 'build/web/version.json' -Raw | ConvertFrom-Json
if ($meta.version -ne '3.2.0' -or [string]$meta.build_number -ne '31') { throw 'Beklenen versiyon 3.2.0+31 degil.' }
if (-not (Test-Path 'build/web/kadro_version.js')) { throw 'Versiyon kontrol dosyasi eksik.' }

Write-Host 'Build basarili: build/web' -ForegroundColor Green
