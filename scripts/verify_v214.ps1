$ErrorActionPreference = "Stop"

function Require-File([string]$Path) {
  if (-not (Test-Path $Path)) {
    Write-Host "HATA: Eksik dosya: $Path" -ForegroundColor Red
    exit 1
  }
  Write-Host "OK: $Path" -ForegroundColor Green
}

$required = @(
  ".\lib\ui\responsive.dart",
  ".\lib\widgets\account_settings_sheet.dart",
  ".\lib\widgets\legal_consent.dart",
  ".\lib\services\app_links.dart",
  ".\web\privacy.html",
  ".\web\terms.html",
  ".\web\account-delete.html",
  ".\supabase\migrations\20261121_mobile_store_compliance.sql",
  ".\supabase\migrations\20261121_v214_security_performance_hardening.sql",
  ".\supabase\functions\delete-account\index.ts",
  ".\supabase\migrations\20261121_v214_ugc_blocking.sql",
  ".\lib\models\blocked_user.dart",
  ".\assets\store\app_icon_1024.png",
  ".\scripts\prepare_mobile_store.ps1",
  ".\scripts\store_preflight.ps1"
)
$required | ForEach-Object { Require-File $_ }

$pubspec = Get-Content .\pubspec.yaml -Raw
if ($pubspec -notmatch 'version:\s*2\.14\.0\+20') { throw "v2.14 version bulunamadi" }
if ($pubspec -notmatch 'url_launcher:\s*6\.3\.1') { throw "url_launcher bulunamadi" }

$home = Get-Content .\lib\screens\home_shell.dart -Raw
if ($home -notmatch 'showAccountSettings') { throw "Hesap/Ayarlar entegrasyonu eksik" }

$repo = Get-Content .\lib\services\supabase_repository.dart -Raw
if ($repo -notmatch "functions\.invoke\('delete-account'\)") { throw "delete-account entegrasyonu eksik" }
if ($repo -notmatch "from\('content_reports'\)") { throw "content report entegrasyonu eksik" }
if ($repo -notmatch 'block_goal_video_uploader_v214') { throw "UGC block entegrasyonu eksik" }

Write-Host "V2.14 kaynak kontrolu basarili." -ForegroundColor Green
