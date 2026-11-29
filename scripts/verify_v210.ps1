$ErrorActionPreference = 'Stop'

function Assert-Contains {
    param([string]$Path,[string]$Pattern,[string]$Label)
    if (-not (Test-Path $Path)) { throw "Eksik dosya: $Path" }
    $hit = Select-String -Path $Path -Pattern $Pattern -SimpleMatch -Quiet
    if (-not $hit) { throw "V2.10 kontrolu BASARISIZ: $Label bulunamadi ($Path)" }
    Write-Host "OK: $Label" -ForegroundColor Green
}

Write-Host '== KadroKurucu v2.10 kaynak kontrolu ==' -ForegroundColor Cyan
Assert-Contains '.\lib\models\match_event.dart' 'penaltyGoal' 'Penalty goal model'
Assert-Contains '.\lib\models\match_event.dart' 'ownGoal' 'Own goal model'
Assert-Contains '.\lib\widgets\match_result_dialog.dart' 'Penaltı Golü' 'Penalty goal UI'
Assert-Contains '.\lib\widgets\match_result_dialog.dart' 'Kendi Kalesine Gol' 'Own goal UI'
Assert-Contains '.\lib\widgets\match_detail_dialog.dart' 'Dialog.fullscreen' 'Mobile fullscreen match detail'

if (Test-Path '.\build\web') {
    $entry = Get-ChildItem '.\build\web' -File | Where-Object { $_.Name -match '^main\.dart(\.[0-9a-f]{8})?\.js$' } | Select-Object -First 1
    if ($null -ne $entry) {
        $penalty = Select-String -Path $entry.FullName -Pattern 'Penaltı Golü' -SimpleMatch -Quiet
        if ($penalty) { Write-Host "OK: Build v2.10 metnini iceriyor ($($entry.Name))" -ForegroundColor Green }
        else { Write-Host 'UYARI: build/web eski olabilir. build_web.ps1 calistir.' -ForegroundColor Yellow }
    }
}

Write-Host 'V2.10 kaynak kontrolu basarili.' -ForegroundColor Green
