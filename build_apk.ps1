param(
    [switch]$release = $true
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")

Write-Host "Building Flutter APK..." -ForegroundColor Cyan

if ($release) {
    flutter build apk --release
} else {
    flutter build apk --debug
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter build failed. Exiting." -ForegroundColor Red
    exit $LASTEXITCODE
}

$appName = "Quest"
$targetDir = "build\app\outputs\flutter-apk"
$modeLabel = if ($release) { "release" } else { "debug" }
$originalApk = "$targetDir\app-$modeLabel.apk"

if (Test-Path $originalApk) {
    Write-Host "Build successful! Cleaning up old builds..." -ForegroundColor Cyan

    $oldApks = Get-ChildItem -Path $targetDir -Filter "$appName-*.apk" -ErrorAction SilentlyContinue
    foreach ($apk in $oldApks) {
        Remove-Item $apk.FullName -Force
        Write-Host "Deleted old build: $($apk.Name)" -ForegroundColor DarkGray
    }

    $buildNum = Get-NextBuildNumber
    $newApkName = "$appName-$modeLabel-$buildNum.apk"
    $newApkPath = "$targetDir\$newApkName"

    Copy-Item -Path $originalApk -Destination $newApkPath -Force
    Publish-IterativeBuild -SourcePaths @($newApkPath) -CleanupPatterns @("Quest-*.apk", "Quest_*.apk")

    Write-Host "`n=======================================================" -ForegroundColor Green
    Write-Host "SUCCESS: APK renamed and ready! (Build #$buildNum)" -ForegroundColor Green
    Write-Host "Location: $newApkPath" -ForegroundColor White
    Write-Host "=======================================================" -ForegroundColor Green
} else {
    Write-Host "Could not find the original $originalApk. Make sure the build succeeded." -ForegroundColor Red
}
