$ErrorActionPreference = 'Stop'

function Assert-Contains($Path, $Pattern, $Title) {
  if (-not (Test-Path $Path)) { throw "Eksik dosya: $Path" }
  $content = Get-Content $Path -Raw
  if ($content -notmatch $Pattern) { throw "HATA: $Title bulunamadi ($Path)" }
  Write-Host "OK: $Title" -ForegroundColor Green
}

Assert-Contains 'lib\widgets\live_match_dialog.dart' 'Maçı Başlat' 'Canli mac UI'
Assert-Contains 'lib\widgets\live_match_dialog.dart' 'Maç Olayı Ekle' 'Canli olay girisi'
Assert-Contains 'lib\models\match_live_status.dart' 'MatchLiveStatus' 'Canli durum modeli'
Assert-Contains 'lib\services\supabase_repository.dart' 'save_live_match_progress_v211' 'Canli progress RPC'
Assert-Contains 'lib\services\supabase_repository.dart' 'set_match_live_state_v211' 'Canli saat RPC'
Assert-Contains 'supabase\migrations\20261119_v2_11_live_match_mode.sql' 'live_elapsed_seconds' 'Canli DB migration'

Write-Host 'V2.11 kaynak kontrolu basarili.' -ForegroundColor Green
