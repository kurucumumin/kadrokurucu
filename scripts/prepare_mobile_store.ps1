param(
  [string]$AndroidApplicationId = "com.kadrokurucu.app",
  [string]$IosBundleId = "com.kadrokurucu.app",
  [string]$AppName = "KadroKurucu"
)

$ErrorActionPreference = "Stop"

function Fail([string]$Message) {
  Write-Host "HATA: $Message" -ForegroundColor Red
  exit 1
}

Write-Host "== KadroKurucu mobil store hazirligi ==" -ForegroundColor Cyan

$versionText = (& flutter --version 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0) { Fail "Flutter PATH uzerinde bulunamadi." }
Write-Host $versionText

if ($versionText -notmatch 'Flutter\s+(\d+)\.(\d+)') {
  Fail "Flutter surumu okunamadi. Flutter stable 3.50+ kullan."
}
$major = [int]$Matches[1]
$minor = [int]$Matches[2]
if ($major -lt 3 -or ($major -eq 3 -and $minor -lt 50)) {
  Fail "Store build icin Flutter 3.50+ gerekli. Once 'flutter channel stable' ve 'flutter upgrade' calistir."
}

if (-not (Test-Path .\supabase.dev.json)) {
  Fail "supabase.dev.json proje kokunde bulunamadi."
}

if (-not (Test-Path .\android) -or -not (Test-Path .\ios)) {
  Write-Host "Android/iOS platform klasorleri olusturuluyor..." -ForegroundColor Yellow
  flutter create --platforms=android,ios,web --org com.kadrokurucu .
  if ($LASTEXITCODE -ne 0) { Fail "flutter create basarisiz oldu." }
}

# Android: applicationId / namespace / MainActivity package.
$gradle = ".\android\app\build.gradle.kts"
if (Test-Path $gradle) {
  $g = Get-Content $gradle -Raw
  $g = [regex]::Replace($g, 'namespace\s*=\s*"[^"]+"', "namespace = `"$AndroidApplicationId`"")
  $g = [regex]::Replace($g, 'applicationId\s*=\s*"[^"]+"', "applicationId = `"$AndroidApplicationId`"")
  $g = $g -replace 'compileSdk\s*=\s*flutter\.compileSdkVersion', 'compileSdk = 36'
  $g = $g -replace 'targetSdk\s*=\s*flutter\.targetSdkVersion', 'targetSdk = 36'
  $g = $g -replace 'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24'
  Set-Content $gradle $g -Encoding UTF8
}

$manifest = ".\android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifest) {
  $m = Get-Content $manifest -Raw
  $m = [regex]::Replace($m, 'android:label="[^"]+"', "android:label=`"$AppName`"")
  Set-Content $manifest $m -Encoding UTF8
}

$activity = Get-ChildItem .\android\app\src\main\kotlin -Filter MainActivity.kt -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
if ($activity) {
  $a = Get-Content $activity.FullName -Raw
  $a = [regex]::Replace($a, '^package\s+[^\r\n]+', "package $AndroidApplicationId", [System.Text.RegularExpressions.RegexOptions]::Multiline)
  $newDir = Join-Path ".\android\app\src\main\kotlin" ($AndroidApplicationId -replace '\.', '\')
  New-Item -ItemType Directory -Force -Path $newDir | Out-Null
  $newPath = Join-Path $newDir "MainActivity.kt"
  Set-Content $newPath $a -Encoding UTF8
  if ($activity.FullName -ne (Resolve-Path $newPath).Path) { Remove-Item $activity.FullName -Force }
}

# iOS: bundle ID, deployment target and app display name.
$pbx = ".\ios\Runner.xcodeproj\project.pbxproj"
if (Test-Path $pbx) {
  $x = Get-Content $pbx -Raw
  $x = [regex]::Replace($x, 'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+)\.RunnerTests;', "PRODUCT_BUNDLE_IDENTIFIER = $IosBundleId.RunnerTests;")
  $x = [regex]::Replace($x, 'PRODUCT_BUNDLE_IDENTIFIER = (?!.*RunnerTests)[^;]+;', "PRODUCT_BUNDLE_IDENTIFIER = $IosBundleId;")
  $x = [regex]::Replace($x, 'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;')
  Set-Content $pbx $x -Encoding UTF8
}

$plist = ".\ios\Runner\Info.plist"
if (Test-Path $plist) {
  $i = Get-Content $plist -Raw
  $i = [regex]::Replace($i, '(<key>CFBundleDisplayName</key>\s*<string>)[^<]+(</string>)', "`$1$AppName`$2")
  if ($i -notmatch 'NSPhotoLibraryUsageDescription') {
    $privacy = "`n`t<key>NSPhotoLibraryUsageDescription</key>`n`t<string>Gol videosu secmek ve maca eklemek icin video arsivine erisim kullanilir.</string>`n"
    $i = $i -replace '</dict>', ($privacy + '</dict>')
  }
  Set-Content $plist $i -Encoding UTF8
}

flutter pub get
if ($LASTEXITCODE -ne 0) { Fail "flutter pub get basarisiz." }

dart run flutter_launcher_icons
if ($LASTEXITCODE -ne 0) { Fail "Launcher icon uretimi basarisiz." }

Write-Host "Mobil platform hazirligi tamamlandi." -ForegroundColor Green
Write-Host "Android applicationId: $AndroidApplicationId"
Write-Host "iOS Bundle ID: $IosBundleId"
Write-Host "Not: iOS IPA yalnizca macOS + Xcode 26+ ortaminda imzalanabilir." -ForegroundColor Yellow
