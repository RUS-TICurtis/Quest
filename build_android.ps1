param(
    [string]$ExportDir = "",
    [switch]$Clean = $false,
    [switch]$SkipChecks = $false,
    [switch]$Offline = $false,
    [switch]$Install = $false,
    [switch]$PruneOld = $false
)

$ErrorActionPreference = "Continue"

. (Join-Path $PSScriptRoot "tool\build_common.ps1")
Set-AndroidJavaHome

if ([string]::IsNullOrWhiteSpace($ExportDir)) {
    $desktop = [Environment]::GetFolderPath("Desktop")
    if ([string]::IsNullOrWhiteSpace($desktop)) {
        $ExportDir = Join-Path $PSScriptRoot "build\android_dist"
    } else {
        $ExportDir = Join-Path $desktop "_iterative_development"
    }
}

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Android Build & Install Tool" -ForegroundColor Cyan
Write-Host " Export Directory: $ExportDir" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Cyan

# 1. Build Target Selection (strictly validated)
Write-Host "`nSelect Android build target:" -ForegroundColor Yellow
Write-Host "  [0] Release APK (arm64-v8a) [Default]" -ForegroundColor White
Write-Host "  [1] Release APK (armeabi-v7a)" -ForegroundColor White
Write-Host "  [2] Release APK (x86_64)" -ForegroundColor White
Write-Host "  [3] Release App Bundle (.aab / Play Store)" -ForegroundColor White
Write-Host "  [4] Release APKs (Split all ABIs)" -ForegroundColor White
Write-Host "  [5] Debug APK (arm64-v8a)" -ForegroundColor White
Write-Host "  [6] Debug APK (Universal)" -ForegroundColor White
Write-Host "  [7] Release APK (Universal / Complete)" -ForegroundColor White
Write-Host "  [8] Profile APK (arm64-v8a)" -ForegroundColor White

$validTargets = @("0", "1", "2", "3", "4", "5", "6", "7", "8")
$targetChoice = $null
while ($null -eq $targetChoice) {
    $raw = (Read-Host "Enter choice [0-8] (press Enter for 0)").Trim()
    if ($raw -eq "") {
        $targetChoice = "0"
    } elseif ($validTargets -contains $raw) {
        $targetChoice = $raw
    } else {
        Write-Host "Invalid choice '$raw'. Enter a number from 0 to 8." -ForegroundColor Red
    }
}

# 1b. Flavor Selection
Write-Host "`nSelect Android build flavor:" -ForegroundColor Yellow
Write-Host "  [0] Prod (com.quest.quest — Quest)" -ForegroundColor White
Write-Host "  [1] Dev  (com.quest.quest.dev — Quest Dev)" -ForegroundColor White
$flavorChoice = $null
while ($null -eq $flavorChoice) {
    $raw = (Read-Host "Enter choice [0-1] (press Enter for 0)").Trim()
    if ($raw -eq "" -or $raw -eq "0") {
        $flavorChoice = "prod"
    } elseif ($raw -eq "1") {
        $flavorChoice = "dev"
    } else {
        Write-Host "Invalid choice '$raw'. Enter 0 or 1." -ForegroundColor Red
    }
}

$isAab = ($targetChoice -eq "3")
$isDebug = ($targetChoice -in @("5", "6"))
$isProfile = ($targetChoice -eq "8")
$buildType = if ($isDebug) { "debug" } elseif ($isProfile) { "profile" } else { "release" }

# 2. Install Selection & Device Pre-check (skip for .aab)
$shouldInstall = $Install
$selectedDevice = $null
if (-not $isAab -and -not $shouldInstall) {
    $installChoice = (Read-Host "`nInstall on connected device after build? [y/N]").Trim().ToLower()
    $shouldInstall = ($installChoice -eq "y" -or $installChoice -eq "yes")
} elseif ($isAab -and $shouldInstall) {
    Write-Host "`n[!] Direct adb install is not supported for .aab bundles; skipping install." -ForegroundColor Yellow
    $shouldInstall = $false
}

if ($shouldInstall) {
    if (-not (Get-Command "adb" -ErrorAction SilentlyContinue)) {
        Write-Host "Error: 'adb' not found on PATH. Install Android platform-tools or build without install." -ForegroundColor Red
        exit 1
    }

    $deviceLines = adb devices | Select-Object -Skip 1 | Where-Object { $_ -match "\tdevice$" }
    $devices = @($deviceLines | ForEach-Object { ($_ -split "\t")[0].Trim() } | Where-Object { $_ -ne "" })

    if ($devices.Count -eq 0) {
        Write-Host "Error: No authorized Android device/emulator connected (check 'adb devices')." -ForegroundColor Red
        exit 1
    } elseif ($devices.Count -eq 1) {
        $selectedDevice = $devices[0]
        Write-Host "Target device: $selectedDevice" -ForegroundColor Green
    } else {
        Write-Host "`nMultiple devices connected:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $devices.Count; $i++) {
            Write-Host "  [$i] $($devices[$i])" -ForegroundColor White
        }
        $devChoice = $null
        while ($null -eq $devChoice) {
            $rawDev = (Read-Host "Select device [0-$($devices.Count - 1)] (press Enter for 0)").Trim()
            if ($rawDev -eq "") {
                $devChoice = 0
            } elseif ($rawDev -match "^\d+$" -and [int]$rawDev -ge 0 -and [int]$rawDev -lt $devices.Count) {
                $devChoice = [int]$rawDev
            } else {
                Write-Host "Invalid device index '$rawDev'." -ForegroundColor Red
            }
        }
        $selectedDevice = $devices[$devChoice]
    }
}

# 3. Pre-build Checks Prompt (matches build_windows.ps1)
if (-not $SkipChecks) {
    $testChoice = (Read-Host "`nRun flutter analyze & unit tests before building? [y/N]").Trim().ToLower()
    if ($testChoice -ne "y" -and $testChoice -ne "yes") {
        $SkipChecks = $true
    }
}

# 4. Export Iteration Numbering
$ext = if ($isAab) { "aab" } else { "apk" }
$existingArtifacts = if (Test-Path $ExportDir) {
    Get-ChildItem -Path $ExportDir -Filter "Quest_*.$ext" -ErrorAction SilentlyContinue
} else { @() }

$maxNum = 0
foreach ($file in $existingArtifacts) {
    if ($file.Name -match "^Quest_(?:(?:prod|dev)_)?(?:release|debug|profile)_(?:.+_)?(\d{4,})\.(?:apk|aab)$") {
        $num = [int]$Matches[1]
        if ($num -gt $maxNum) { $maxNum = $num }
    }
}

$lastLabel = if ($maxNum -gt 0) { $maxNum.ToString("D4") } else { "none (will start at 0001)" }
$nextNum = $maxNum + 1
$sameNum = if ($maxNum -gt 0) { $maxNum } else { 1 }

Write-Host "`nSelect export iteration rename (last: $lastLabel):" -ForegroundColor Yellow
Write-Host "  [1] Increase by 1 -> $($nextNum.ToString('D4')) [Default, keeps old builds]" -ForegroundColor White
Write-Host "  [2] Keep same     -> $($sameNum.ToString('D4')) [Overwrites matching]" -ForegroundColor White
Write-Host "  [3] Manual input  (number or custom suffix)" -ForegroundColor White
Write-Host "  [4] Skip export   (do not copy/rename to export directory)" -ForegroundColor White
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

# 5. Optional Clean
if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

# 6. Optional Code Quality Check & Unit Tests
if (-not $SkipChecks) {
    Write-Host "`n[1/4] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }

    Write-Host "`n[1b/4] Running Unit Tests (flutter test --no-pub)..." -ForegroundColor Yellow
    flutter test --no-pub
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Tests failed. Fix issues before building." -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "`n[1/4] Skipping pre-build analyze/tests." -ForegroundColor Gray
}

# 7. Build Android Artifact
$artifactKind = if ($isAab) { "App Bundle (.aab)" } else { "APK" }
Write-Host "`n[2/4] Building Android $buildType $artifactKind (flavor: $flavorChoice)..." -ForegroundColor Yellow
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

$artifactPath = $null
$flutterArgs = @("build")

if ($isAab) {
    $flutterArgs += "appbundle", "--flavor", $flavorChoice, "--release"
    $artifactPath = "build\app\outputs\bundle\${flavorChoice}Release\app-${flavorChoice}-release.aab"
} else {
    $flutterArgs += "apk", "--flavor", $flavorChoice
    switch ($targetChoice) {
        "0" {
            $flutterArgs += "--release", "--target-platform", "android-arm64", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-arm64-v8a-${flavorChoice}-release.apk"
        }
        "1" {
            $flutterArgs += "--release", "--target-platform", "android-arm", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-armeabi-v7a-${flavorChoice}-release.apk"
        }
        "2" {
            $flutterArgs += "--release", "--target-platform", "android-x64", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-x86_64-${flavorChoice}-release.apk"
        }
        "4" {
            $flutterArgs += "--release", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-arm64-v8a-${flavorChoice}-release.apk"
        }
        "5" {
            $flutterArgs += "--debug", "--target-platform", "android-arm64", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-arm64-v8a-${flavorChoice}-debug.apk"
        }
        "6" {
            $flutterArgs += "--debug"
            $artifactPath = "build\app\outputs\flutter-apk\app-${flavorChoice}-debug.apk"
        }
        "7" {
            $flutterArgs += "--release"
            $artifactPath = "build\app\outputs\flutter-apk\app-${flavorChoice}-release.apk"
        }
        "8" {
            $flutterArgs += "--profile", "--target-platform", "android-arm64", "--split-per-abi"
            $artifactPath = "build\app\outputs\flutter-apk\app-arm64-v8a-${flavorChoice}-profile.apk"
        }
    }
}

$flutterArgs += "--dart-define=FLAVOR=$flavorChoice"
if ($buildType -eq "release") {
    $flutterArgs += "--obfuscate", "--split-debug-info=build/symbols/android/$flavorChoice"
}
$needsPubGet = (-not $Offline) -and (Test-NeedsPubGet -DidClean:$Clean)
if (-not $needsPubGet) {
    $flutterArgs += "--no-pub"
    Write-Host "Using cached dependencies (--no-pub)." -ForegroundColor DarkGray
} else {
    Write-Host "Dependencies changed or build directory missing — running pub get." -ForegroundColor DarkGray
}

& flutter @flutterArgs
$stopwatch.Stop()

if ($LASTEXITCODE -eq 0 -and $needsPubGet) {
    Update-PubDepsHash
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Android build failed after $([math]::Round($stopwatch.Elapsed.TotalSeconds, 1))s!" -ForegroundColor Red
    exit 1
}

$elapsed = [math]::Round($stopwatch.Elapsed.TotalSeconds, 1)
if (Test-Path $artifactPath) {
    $sizeMB = [math]::Round((Get-Item $artifactPath).Length / 1MB, 2)
    Write-Host "Build succeeded in ${elapsed}s: $artifactPath ($sizeMB MB)" -ForegroundColor Green
} else {
    Write-Host "Build succeeded in ${elapsed}s: $artifactPath" -ForegroundColor Green
}

# 8. Export (preserves prior builds unless -PruneOld or overwrite choice [2])
Write-Host "`n[3/4] Exporting artifacts..." -ForegroundColor Yellow
if (-not $skipExport) {
    if (-not (Test-Path $ExportDir)) {
        New-Item -ItemType Directory -Path $ExportDir -Force | Out-Null
    }

    if ($PruneOld -and $existingArtifacts) {
        $existingArtifacts | Remove-Item -Force
        Write-Host "Pruned $($existingArtifacts.Count) previous Quest_*.$ext artifact(s)." -ForegroundColor DarkGray
    }

    if ($targetChoice -eq "4") {
        $targetDir = Split-Path -Path $artifactPath -Parent
        $generatedApks = Get-ChildItem -Path $targetDir -Filter "app-*-${flavorChoice}-release.apk" -ErrorAction SilentlyContinue
        if (-not $generatedApks) {
            $generatedApks = Get-ChildItem -Path $targetDir -Filter "app-${flavorChoice}-*-release.apk" -ErrorAction SilentlyContinue
        }
        foreach ($apk in $generatedApks) {
            $abi = (($apk.Name -replace '^app-', '') -replace "-${flavorChoice}", '') -replace '-release\.apk$', ''
            $abi = $abi.Trim('-')
            $destApk = Join-Path $ExportDir "Quest_${flavorChoice}_${buildType}_${abi}_${iterSuffix}.apk"
            $apkSizeMB = [math]::Round($apk.Length / 1MB, 2)
            Copy-Item -Path $apk.FullName -Destination $destApk -Force
            Write-Host "Copied to: $destApk ($apkSizeMB MB)" -ForegroundColor Green
        }
    } else {
        $abiTag = switch ($targetChoice) {
            "0" { "arm64_" }
            "1" { "arm_" }
            "2" { "x64_" }
            "5" { "arm64_" }
            "8" { "arm64_" }
            default { "" }
        }
        $destFile = Join-Path $ExportDir "Quest_${flavorChoice}_${buildType}_${abiTag}${iterSuffix}.$ext"
        Copy-Item -Path $artifactPath -Destination $destFile -Force
        Write-Host "Copied to: $destFile" -ForegroundColor Green
    }
} else {
    Write-Host "Skipped export to $ExportDir" -ForegroundColor Yellow
}

# 9. Install on Selected Device
if ($shouldInstall) {
    $installApkPath = $artifactPath
    if ($targetChoice -eq "4") {
        $deviceAbi = (adb -s $selectedDevice shell getprop ro.product.cpu.abi 2>$null).Trim()
        if (-not [string]::IsNullOrWhiteSpace($deviceAbi)) {
            $matchedApk = Join-Path (Split-Path -Path $artifactPath -Parent) "app-$deviceAbi-${flavorChoice}-release.apk"
            if (-not (Test-Path $matchedApk)) {
                $matchedApk = Join-Path (Split-Path -Path $artifactPath -Parent) "app-${flavorChoice}-$deviceAbi-release.apk"
            }
            if (Test-Path $matchedApk) {
                $installApkPath = $matchedApk
                Write-Host "Matched device ABI '$deviceAbi' -> $installApkPath" -ForegroundColor Cyan
            }
        }
    }

    Write-Host "`n[4/4] Installing APK on $selectedDevice..." -ForegroundColor Yellow
    if (Test-Path $installApkPath) {
        adb -s $selectedDevice install -r $installApkPath
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Installed successfully on $selectedDevice!" -ForegroundColor Green
        } else {
            Write-Host "adb install failed. Check device connection." -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "APK not found at $installApkPath" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "`n[4/4] Skipping device install." -ForegroundColor Gray
}

Write-Host "`n=======================================================" -ForegroundColor Green
Write-Host "ANDROID BUILD COMPLETE! ($buildType, ${elapsed}s)" -ForegroundColor Green
Write-Host "=======================================================" -ForegroundColor Green
