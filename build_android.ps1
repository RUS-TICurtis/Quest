param(
    [switch]$Clean = $false,
    [switch]$SkipAnalyze = $false
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Android Build & Install Tool" -ForegroundColor Cyan
Write-Host "=======================================================" -ForegroundColor Cyan

Write-Host "`nSelect Android build target:" -ForegroundColor Yellow
Write-Host "  [0] Release APK (arm64-v8a) [Default]" -ForegroundColor White
Write-Host "  [1] Release APK (armeabi-v7a)" -ForegroundColor White
Write-Host "  [2] Release APK (x86_64)" -ForegroundColor White
Write-Host "  [3] Release APK (x86)" -ForegroundColor White
Write-Host "  [4] Release APKs (Split all ABIs)" -ForegroundColor White
Write-Host "  [5] Debug APK" -ForegroundColor White
$targetChoice = (Read-Host "Enter choice [0-5] (press Enter for 0)").Trim()

$installChoice = (Read-Host "Install on connected device after build? [y/N]").Trim().ToLower()
$shouldInstall = ($installChoice -eq "y" -or $installChoice -eq "yes")

if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
}

if (-not $SkipAnalyze) {
    Write-Host "`n[1/3] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }
}

Write-Host "`n[2/3] Building Android APK..." -ForegroundColor Yellow
$apkPath = $null

switch ($targetChoice) {
    "1" {
        flutter build apk --release --target-platform android-arm
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "2" {
        flutter build apk --release --target-platform android-x64
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "3" {
        flutter build apk --release --target-platform android-x86
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "4" {
        flutter build apk --release --split-per-abi
        $apkPath = "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
    }
    "5" {
        flutter build apk --debug
        $apkPath = "build\app\outputs\flutter-apk\app-debug.apk"
    }
    default {
        flutter build apk --release --target-platform android-arm64
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Android build failed!" -ForegroundColor Red
    exit 1
}

Write-Host "Build succeeded: $apkPath" -ForegroundColor Green

$buildNum = Get-NextBuildNumber
$targetDir = Split-Path -Path $apkPath -Parent
$renamedApks = @()

if ($targetChoice -eq "4") {
    $generatedApks = Get-ChildItem -Path $targetDir -Filter "app-*-release.apk" -ErrorAction SilentlyContinue
    foreach ($apk in $generatedApks) {
        $newName = ($apk.Name -replace '^app-', 'Quest-') -replace '\.apk$', "-$buildNum.apk"
        $dest = Join-Path $targetDir $newName
        Copy-Item -Path $apk.FullName -Destination $dest -Force
        $renamedApks += $dest
    }
} else {
    $modeLabel = if ($targetChoice -eq "5") { "debug" } else { "release" }
    $dest = Join-Path $targetDir "Quest-$modeLabel-$buildNum.apk"
    Copy-Item -Path $apkPath -Destination $dest -Force
    $renamedApks += $dest
}

Publish-IterativeBuild -SourcePaths $renamedApks

if ($shouldInstall) {
    Write-Host "`n[3/3] Installing APK on connected device..." -ForegroundColor Yellow
    if (Test-Path $apkPath) {
        adb install -r $apkPath
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Installed successfully!" -ForegroundColor Green
        } else {
            Write-Host "adb install failed. Check device connection." -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "APK not found at $apkPath" -ForegroundColor Red
        exit 1
    }
}
