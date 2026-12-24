param(
    [switch]$Clean = $false,
    [switch]$SkipChecks = $false,
    [switch]$Offline = $false
)

$studioJbr = "C:\Program Files\Android\Android Studio\jbr"
if (Test-Path $studioJbr) {
    $env:JAVA_HOME = $studioJbr
    $env:PATH = "$studioJbr\bin;$env:PATH"
}

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Android Build & Install Tool" -ForegroundColor Cyan
Write-Host "=======================================================" -ForegroundColor Cyan

Write-Host "`nSelect Android build target:" -ForegroundColor Yellow
Write-Host "  [0] Release APK (arm64-v8a) [Default]" -ForegroundColor White
Write-Host "  [1] Release APK (armeabi-v7a)" -ForegroundColor White
Write-Host "  [2] Release APK (x86_64)" -ForegroundColor White
Write-Host "  [3] Release APK (x86)" -ForegroundColor White
Write-Host "  [4] Release APKs (Split all ABIs)" -ForegroundColor White
Write-Host "  [5] Debug APK (arm64-v8a)" -ForegroundColor White
Write-Host "  [6] Debug APK (Universal)" -ForegroundColor White
Write-Host "  [7] Release APK (Universal / Complete)" -ForegroundColor White
$targetChoice = (Read-Host "Enter choice [0-7] (press Enter for 0)").Trim()

$installChoice = (Read-Host "Install on connected device after build? [y/N]").Trim().ToLower()
$shouldInstall = ($installChoice -eq "y" -or $installChoice -eq "yes")

if (-not $SkipChecks) {
    $testChoice = (Read-Host "Run flutter analyze & unit tests before building? [y/N]").Trim().ToLower()
    if ($testChoice -ne "y" -and $testChoice -ne "yes") {
        $SkipChecks = $true
    }
}

$isRelease = ($targetChoice -notin @("5", "6"))

$exportDir = "C:\Users\Curtis\Desktop\_iterative_development"
$buildType = if ($isRelease) { "release" } else { "debug" }
$existingApks = if (Test-Path $exportDir) {
    Get-ChildItem -Path $exportDir -Filter "Quest_*.apk" -ErrorAction SilentlyContinue
} else { @() }
$maxNum = 0
foreach ($file in $existingApks) {
    if ($file.Name -match "Quest_(?:release|debug|profile)_(?:[^_]+_)?(\d+)") {
        $num = [int]$Matches[1]
        if ($num -gt $maxNum) { $maxNum = $num }
    }
}

$lastLabel = if ($maxNum -gt 0) { $maxNum.ToString("D4") } else { "none (will start at 0001)" }
$nextNum = $maxNum + 1
$sameNum = if ($maxNum -gt 0) { $maxNum } else { 1 }

Write-Host "`nSelect export iteration rename (last: $lastLabel):" -ForegroundColor Yellow
Write-Host "  [1] Increase by 1 -> $($nextNum.ToString('D4')) [Default]" -ForegroundColor White
Write-Host "  [2] Keep same     -> $($sameNum.ToString('D4'))" -ForegroundColor White
Write-Host "  [3] Manual input  (number or custom suffix)" -ForegroundColor White
Write-Host "  [4] Skip export   (do not copy/rename to _iterative_development)" -ForegroundColor White
$iterChoice = (Read-Host "Enter choice [1-4] (press Enter for 1)").Trim()

$skipExport = $false
$iterSuffix = $nextNum.ToString("D4")
switch ($iterChoice) {
    "2" { $iterSuffix = $sameNum.ToString("D4") }
    "3" {
        $manual = (Read-Host "Enter iteration number or custom suffix").Trim()
        if ($manual -match "^\d+$") {
            $iterSuffix = ([int]$manual).ToString("D4")
        } elseif ($manual -ne "") {
            $iterSuffix = $manual -replace '[\\/:*?"<>|]', '_'
        }
    }
    "4" { $skipExport = $true }
    default { $iterSuffix = $nextNum.ToString("D4") }
}

if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

if (-not $SkipChecks) {
    Write-Host "`n[1/3] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }

    Write-Host "`n[1b/3] Running Unit Tests (flutter test --no-pub)..." -ForegroundColor Yellow
    flutter test --no-pub
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Tests failed. Fix issues before building." -ForegroundColor Red
        exit 1
    }
}

Write-Host "`n[2/3] Building Android APK..." -ForegroundColor Yellow
$apkPath = $null
$flutterArgs = @("build", "apk")

switch ($targetChoice) {
    "1" {
        $flutterArgs += "--release", "--target-platform", "android-arm"
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "2" {
        $flutterArgs += "--release", "--target-platform", "android-x64"
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "3" {
        $flutterArgs += "--release", "--target-platform", "android-x86"
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    "4" {
        $flutterArgs += "--release", "--split-per-abi"
        $apkPath = "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
    }
    "5" {
        $flutterArgs += "--debug", "--target-platform", "android-arm64"
        $apkPath = "build\app\outputs\flutter-apk\app-debug.apk"
    }
    "6" {
        $flutterArgs += "--debug"
        $apkPath = "build\app\outputs\flutter-apk\app-debug.apk"
    }
    "7" {
        $flutterArgs += "--release"
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
    default {
        $flutterArgs += "--release", "--target-platform", "android-arm64"
        $apkPath = "build\app\outputs\flutter-apk\app-release.apk"
    }
}

if ($Offline) { $flutterArgs += "--no-pub" }

& flutter @flutterArgs
if ($LASTEXITCODE -ne 0) {
    Write-Host "Android build failed!" -ForegroundColor Red
    exit 1
}

Write-Host "Build succeeded: $apkPath" -ForegroundColor Green

if (-not $skipExport) {
    if (-not (Test-Path $exportDir)) {
        New-Item -ItemType Directory -Path $exportDir -Force | Out-Null
    }

    if ($existingApks) {
        $existingApks | Remove-Item -Force
    }

    if ($targetChoice -eq "4") {
        $targetDir = Split-Path -Path $apkPath -Parent
        $generatedApks = Get-ChildItem -Path $targetDir -Filter "app-*-release.apk" -ErrorAction SilentlyContinue
        foreach ($apk in $generatedApks) {
            $abi = ($apk.Name -replace '^app-', '') -replace '-release\.apk$', ''
            $destApk = Join-Path $exportDir "Quest_${buildType}_${abi}_${iterSuffix}.apk"
            Copy-Item -Path $apk.FullName -Destination $destApk -Force
            Write-Host "Copied to: $destApk" -ForegroundColor Green
        }
    } else {
        $destApk = Join-Path $exportDir "Quest_${buildType}_${iterSuffix}.apk"
        Copy-Item -Path $apkPath -Destination $destApk -Force
        Write-Host "Copied to: $destApk" -ForegroundColor Green
    }
} else {
    Write-Host "Skipped export to $exportDir" -ForegroundColor Yellow
}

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
