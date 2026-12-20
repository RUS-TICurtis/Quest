param(
    [switch]$release = $true
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")

Write-Host "Building Flutter ARM64 APK..." -ForegroundColor Cyan

if ($release) {
    flutter build apk --release --target-platform android-arm64 --split-per-abi
} else {
    flutter build apk --debug --target-platform android-arm64 --split-per-abi
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter build failed. Exiting." -ForegroundColor Red
    exit $LASTEXITCODE
}

$appName = "Quest"
$targetDir = "build\app\outputs\flutter-apk"
$modeLabel = if ($release) { "release" } else { "debug" }

Write-Host "Build successful! Cleaning up old builds..." -ForegroundColor Cyan

$oldApks = Get-ChildItem -Path $targetDir -Filter "$appName-*.apk" -ErrorAction SilentlyContinue
foreach ($apk in $oldApks) {
    Remove-Item $apk.FullName -Force
    Write-Host "Deleted old build: $($apk.Name)" -ForegroundColor DarkGray
}

$buildNum = Get-NextBuildNumber
$generatedApks = Get-ChildItem -Path $targetDir -Filter "app-*-$modeLabel.apk" -ErrorAction SilentlyContinue

if ($generatedApks.Count -gt 0) {
    $renamedApks = @()
    Write-Host "`n=======================================================" -ForegroundColor Green
    Write-Host "SUCCESS: ARM64 APK built and renamed! (Build #$buildNum)" -ForegroundColor Green

    foreach ($apk in $generatedApks) {
        $newName = ($apk.Name -replace '^app-', "$appName-") -replace '\.apk$', "-$buildNum.apk"
        $newApkPath = "$targetDir\$newName"
        Copy-Item -Path $apk.FullName -Destination $newApkPath -Force
        $renamedApks += $newApkPath
        Write-Host "Location: $newApkPath" -ForegroundColor White

        Write-Host "`nInstalling to connected device..." -ForegroundColor Cyan
        if (Get-Command adb -ErrorAction SilentlyContinue) {
            adb install -r $newApkPath
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Successfully installed $newName" -ForegroundColor Green
            } else {
                Write-Host "Failed to install to device. Make sure a device is connected and unlocked." -ForegroundColor Red
            }
        } else {
            Write-Host "ERROR: 'adb' is not recognized. Please add Android SDK platform-tools to your system PATH." -ForegroundColor Red
        }
    }

    Publish-IterativeBuild -SourcePaths $renamedApks -CleanupPatterns @("Quest-*.apk", "Quest_*.apk")
    Write-Host "=======================================================" -ForegroundColor Green
} else {
    Write-Host "Could not find any APKs. Make sure the build succeeded." -ForegroundColor Red
}
