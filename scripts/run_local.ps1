$ErrorActionPreference = 'Stop'

if (-not (Test-Path 'supabase.dev.json')) {
    Write-Host 'HATA: supabase.dev.json bulunamadi.' -ForegroundColor Red
    exit 2
}

& flutter clean
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& flutter run -d chrome --dart-define-from-file=supabase.dev.json
exit $LASTEXITCODE
