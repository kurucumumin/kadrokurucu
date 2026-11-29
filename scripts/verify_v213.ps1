$ErrorActionPreference = 'Stop'

function Assert-Contains($Path, $Pattern, $Label) {
  if (-not (Test-Path $Path)) { throw "Eksik dosya: $Path" }
  $content = Get-Content $Path -Raw
  if ($content -notmatch $Pattern) { throw "Eksik: $Label ($Path)" }
  Write-Host "OK: $Label" -ForegroundColor Green
}

function Assert-NotContains($Path, $Pattern, $Label) {
  if (-not (Test-Path $Path)) { throw "Eksik dosya: $Path" }
  $content = Get-Content $Path -Raw
  if ($content -match $Pattern) { throw "Hatali: $Label ($Path)" }
  Write-Host "OK: $Label" -ForegroundColor Green
}

Assert-Contains 'lib/models/app_notification.dart' 'class AppNotification' 'v2.12 bildirim modeli'
Assert-Contains 'lib/widgets/notification_center.dart' 'Notification|Bildirim' 'Bildirim merkezi UI'
Assert-Contains 'lib/screens/home_shell.dart' 'unreadNotificationCount' 'Header bildirim rozeti'
Assert-NotContains 'lib/services/supabase_repository.dart' 'const\s+SupabaseRepository\(' 'SupabaseRepository mutable constructor'
Assert-Contains 'lib/models/match_event.dart' 'penaltySaved' 'Canli Mac 2.0 eventleri'
Assert-Contains 'lib/widgets/live_match_dialog.dart' 'Gol videosu' 'Canli gol videosu UI'
Assert-Contains 'lib/screens/stats_hub_page.dart' 'Performans . Son 10 Mac|Performans • Son 10 Maç' 'Performans paneli'
Assert-Contains 'lib/screens/player_pool_page.dart' 'Davet olustur|Davet oluştur' 'Oyuncu daveti UI'
Assert-Contains 'lib/widgets/identity_chooser_dialog.dart' 'Davetle profili bagla|Davetle profili bağla' 'Davet kullanma UI'
Assert-Contains 'supabase/migrations/20261119_v2_12_notifications.sql' 'create table if not exists public.notifications' 'v2.12 notification migration'
Assert-Contains 'supabase/migrations/20261119_v2_13_live2_performance_invites_goal_video.sql' 'goal-videos' 'Gol videosu Storage migration'
Assert-Contains 'pubspec.yaml' 'file_picker: 8.3.2' 'file_picker dependency (Dart 3.4 compatible)'
Assert-Contains 'pubspec.yaml' 'video_player: 2.9.5' 'video_player dependency'

Write-Host 'V2.13.2 kaynak kontrolu basarili.' -ForegroundColor Green
