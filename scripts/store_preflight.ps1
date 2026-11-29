$ErrorActionPreference = "Stop"

function Step([string]$Title, [scriptblock]$Block) {
  Write-Host "== $Title ==" -ForegroundColor Cyan
  & $Block
  if ($LASTEXITCODE -ne 0) {
    Write-Host "HATA: $Title basarisiz. Exit code: $LASTEXITCODE" -ForegroundColor Red
    exit $LASTEXITCODE
  }
}

if (-not (Test-Path .\supabase.dev.json)) {
  Write-Host "HATA: supabase.dev.json bulunamadi." -ForegroundColor Red
  exit 1
}

Step "flutter pub get" { flutter pub get }
Step "flutter analyze" { flutter analyze }
Step "flutter test" { flutter test }

if (Test-Path .\android) {
  Step "Android App Bundle" { flutter build appbundle --release --dart-define-from-file=supabase.dev.json }
}

if ($IsMacOS -and (Test-Path .\ios)) {
  Step "iOS IPA" { flutter build ipa --release --dart-define-from-file=supabase.dev.json }
} else {
  Write-Host "iOS IPA testi macOS + Xcode 26+ uzerinde calistirilmalidir." -ForegroundColor Yellow
}

Write-Host "Store preflight tamamlandi." -ForegroundColor Green
