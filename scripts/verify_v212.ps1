$ErrorActionPreference = 'Stop'

function Assert-Contains($Path, $Pattern, $Title) {
  if (-not (Test-Path $Path)) { throw "Eksik dosya: $Path" }
  $content = Get-Content $Path -Raw
  if ($content -notmatch $Pattern) { throw "HATA: $Title bulunamadi ($Path)" }
  Write-Host "OK: $Title" -ForegroundColor Green
}

Assert-Contains 'lib\models\app_notification.dart' 'class AppNotification' 'Bildirim modeli'
Assert-Contains 'lib\widgets\notification_center.dart' 'Bildirimler' 'Bildirim merkezi UI'
Assert-Contains 'lib\screens\home_shell.dart' 'notifications_outlined' 'Header bildirim ikonu'
Assert-Contains 'lib\services\supabase_repository.dart' 'subscribeNotifications' 'Realtime bildirim aboneligi'
Assert-Contains 'lib\services\app_controller.dart' 'sendAttendanceReminder' 'Katılım hatirlatma controller'
Assert-Contains 'lib\widgets\match_detail_dialog.dart' 'Katılım hatırlatması gönder' 'Katılım hatirlatma UI'
Assert-Contains 'supabase\migrations\20261119_v2_12_notifications.sql' 'notifications' 'Bildirim DB migration'
Assert-Contains 'supabase\migrations\20261119_v2_12_notifications.sql' 'supabase_realtime' 'Realtime publication'

Write-Host 'V2.12 kaynak kontrolu basarili.' -ForegroundColor Green
