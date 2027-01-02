param(
    [switch]$release = $true,
    [switch]$DebugBuild = $false,
    [switch]$Offline = $false,
    [switch]$PruneOld = $false,
    [switch]$Install = $false,
    [switch]$NoInstall = $false,
    [string]$Flavor = "prod"
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")
Set-AndroidJavaHome

$isRelease = $release -and (-not $DebugBuild)
$modeLabel = if ($isRelease) { "release" } else { "debug" }

# Auto-detect adb & connected devices before building
$shouldInstall = $false
$selectedDevice = $null

if (-not $NoInstall) {
    if (Get-Command "adb" -ErrorAction SilentlyContinue) {
        $deviceLines = adb devices | Select-Object -Skip 1 | Where-Object { $_ -match "\tdevice$" }
        $devices = @($deviceLines | ForEach-Object { ($_ -split "\t")[0].Trim() } | Where-Object { $_ -ne "" })

        if ($devices.Count -eq 0) {
            if ($Install) {
                Write-Host "ERROR: -Install was requested, but no authorized Android device/emulator is connected." -ForegroundColor Red
                exit 1
            }
            Write-Host "No connected Android device detected — will build & export only." -ForegroundColor DarkGray
        } else {
            if ($Install) {
                $shouldInstall = $true
            } else {
                $promptText = if ($devices.Count -eq 1) {
                    "Device detected ($($devices[0])). Install after build? [Y/n]"
                } else {
                    "$($devices.Count) devices detected. Install after build? [Y/n]"
                }
                $ans = (Read-Host $promptText).Trim().ToLower()
                $shouldInstall = ($ans -eq "" -or $ans -eq "y" -or $ans -eq "yes")
            }

            if ($shouldInstall) {
                if ($devices.Count -eq 1) {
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
        }
    } elseif ($Install) {
        Write-Host "ERROR: 'adb' not found on PATH. Add Android SDK platform-tools to PATH." -ForegroundColor Red
        exit 1
    } else {
        Write-Host "'adb' not found on PATH — will build & export only." -ForegroundColor DarkGray
    }
}

Write-Host "`nBuilding Flutter ARM64 APK ($Flavor / $modeLabel)..." -ForegroundColor Cyan
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

$flutterArgs = @("build", "apk", "--flavor", $Flavor, "--$modeLabel", "--target-platform", "android-arm64", "--split-per-abi", "--dart-define=FLAVOR=$Flavor")
if ($isRelease) {
    $flutterArgs += "--obfuscate", "--split-debug-info=build/symbols/android/$Flavor"
}
Write-Host "Building with flavor: $Flavor" -ForegroundColor DarkGray
$needsPubGet = (-not $Offline) -and (Test-NeedsPubGet)
if (-not $needsPubGet) {
    $flutterArgs += "--no-pub"
    Write-Host "Using cached dependencies (--no-pub)." -ForegroundColor DarkGray
} else {
    Write-Host "Dependencies changed or missing — running pub get." -ForegroundColor DarkGray
}

& flutter @flutterArgs
$stopwatch.Stop()
if ($LASTEXITCODE -eq 0 -and $needsPubGet) {
    Update-PubDepsHash
}
$elapsed = [math]::Round($stopwatch.Elapsed.TotalSeconds, 1)

if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter build failed after ${elapsed}s. Exiting." -ForegroundColor Red
    exit $LASTEXITCODE
}

$appName = Split-Path -Path (Get-Location).Path -Leaf
if ([string]::IsNullOrWhiteSpace($appName)) { $appName = "Quest" }
$targetDir = "build\app\outputs\flutter-apk"
$expectedApk = Join-Path $targetDir "app-arm64-v8a-$Flavor-$modeLabel.apk"
if (-not (Test-Path $expectedApk)) {
    $altApk = Join-Path $targetDir "app-$Flavor-$modeLabel.apk"
    if (Test-Path $altApk) { $expectedApk = $altApk }
}

if (-not (Test-Path $expectedApk)) {
    Write-Host "Could not find $expectedApk. Make sure the build succeeded." -ForegroundColor Red
    exit 1
}

# Remove prior numbered copies inside build/ so stale APKs do not accumulate
Get-ChildItem -Path $targetDir -Filter "$appName-*.apk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
$buildNum = Get-NextBuildNumber -AppName $appName -Platform "android"
$newName = "$appName-$Flavor-arm64-v8a-$modeLabel-$buildNum.apk"
$newApkPath = Join-Path $targetDir $newName

Copy-Item -Path $expectedApk -Destination $newApkPath -Force
$sizeMB = [math]::Round((Get-Item $newApkPath).Length / 1MB, 2)

Write-Host "`n=======================================================" -ForegroundColor Green
Write-Host "SUCCESS: ARM64 APK ready! (Build #$buildNum, ${elapsed}s, $sizeMB MB)" -ForegroundColor Green
Write-Host "Location: $newApkPath" -ForegroundColor White

if ($shouldInstall -and $selectedDevice) {
    Write-Host "`nInstalling to $selectedDevice..." -ForegroundColor Cyan
    adb -s $selectedDevice install -r $newApkPath
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Failed to install to $selectedDevice. Check device connection and unlock state." -ForegroundColor Red
        exit 1
    }
    Write-Host "Successfully installed $newName on $selectedDevice!" -ForegroundColor Green
}

Publish-IterativeBuild -SourcePaths @($newApkPath) -CleanupPatterns @("$appName-*.apk", "${appName}_*.apk") -PruneOld:$PruneOld
Write-Host "=======================================================" -ForegroundColor Green
