param(
    [string]$Project = "",
    [string]$Action = "",
    [switch]$List = $false
)

$builderHome = Join-Path $env:USERPROFILE ".builder"
$configPath = Join-Path $builderHome "config.json"

$buildRoot = $env:BUILD_ROOT
$scriptsRoot = $null

if (Test-Path $configPath) {
    $cfg = Get-Content -Path $configPath -Raw | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace($buildRoot) -and $cfg.buildRoot) {
        $buildRoot = $cfg.buildRoot
    }
    if ($cfg.scriptsRoot) {
        $scriptsRoot = $cfg.scriptsRoot
    }
}

if ([string]::IsNullOrWhiteSpace($buildRoot)) {
    $buildRoot = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Documents\_Github"
}
if ([string]::IsNullOrWhiteSpace($scriptsRoot)) {
    $scriptsRoot = Join-Path $buildRoot "Quest"
}

if (-not (Test-Path $buildRoot)) {
    Write-Host "ERROR: BUILD_ROOT directory not found: $buildRoot" -ForegroundColor Red
    Write-Host "Set `$env:BUILD_ROOT or re-run install_builder.ps1 -BuildRoot <path>." -ForegroundColor Yellow
    exit 1
}

function Get-BuildableProjects {
    param([string]$Root)
    $found = @()
    Get-ChildItem -Path $Root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $dir = $_.FullName
        $isFlutter = Test-Path (Join-Path $dir "pubspec.yaml")
        $isKotlin = (-not $isFlutter) -and (
            (Test-Path (Join-Path $dir "build.gradle.kts")) -or
            (Test-Path (Join-Path $dir "build.gradle")) -or
            (Test-Path (Join-Path $dir "settings.gradle.kts")) -or
            (Test-Path (Join-Path $dir "settings.gradle")) -or
            (Test-Path (Join-Path $dir "app\build.gradle.kts")) -or
            (Test-Path (Join-Path $dir "app\build.gradle"))
        )
        if ($isFlutter -or $isKotlin) {
            $type = if ($isFlutter) { "Flutter" } else { "Kotlin" }
            $hasAndroid = (Test-Path (Join-Path $dir "android")) -or $isKotlin
            $hasWindows = Test-Path (Join-Path $dir "windows")
            $found += [PSCustomObject]@{
                Name       = $_.Name
                Path       = $dir
                Type       = $type
                HasAndroid = $hasAndroid
                HasWindows = $hasWindows
            }
        }
    }
    return @($found | Sort-Object Type, Name)
}

$projects = Get-BuildableProjects -Root $buildRoot
if ($projects.Count -eq 0) {
    Write-Host "No Flutter or Kotlin/Gradle projects found in: $buildRoot" -ForegroundColor Yellow
    exit 1
}

if ($List) {
    Write-Host "Buildable projects in ${buildRoot}:" -ForegroundColor Cyan
    foreach ($p in $projects) {
        $targets = @()
        if ($p.HasAndroid) { $targets += "Android" }
        if ($p.HasWindows) { $targets += "Windows" }
        $tStr = if ($targets.Count -gt 0) { $targets -join ", " } else { "General" }
        Write-Host ("  [{0,-7}] {1,-26} ({2})" -f $p.Type, $p.Name, $tStr)
    }
    exit 0
}

# Select Project
$selected = $null
if (-not [string]::IsNullOrWhiteSpace($Project)) {
    $selected = $projects | Where-Object { $_.Name -ieq $Project -or $_.Name -ilike "*$Project*" } | Select-Object -First 1
    if (-not $selected) {
        Write-Host "ERROR: No project matching '$Project' in $buildRoot" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "=======================================================" -ForegroundColor Cyan
    Write-Host " Global Builder  ($buildRoot)" -ForegroundColor Cyan
    Write-Host "=======================================================" -ForegroundColor Cyan
    for ($i = 0; $i -lt $projects.Count; $i++) {
        $p = $projects[$i]
        $targets = @()
        if ($p.HasAndroid) { $targets += "Android" }
        if ($p.HasWindows) { $targets += "Windows" }
        $tStr = if ($targets.Count -gt 0) { $targets -join "/" } else { "General" }
        Write-Host ("  [{0}] [{1,-7}] {2} ({3})" -f $i, $p.Type, $p.Name, $tStr) -ForegroundColor White
    }
    $choice = $null
    while ($null -eq $choice) {
        $raw = (Read-Host "`nSelect project [0-$($projects.Count - 1)]").Trim()
        if ($raw -match "^\d+$" -and [int]$raw -ge 0 -and [int]$raw -lt $projects.Count) {
            $choice = [int]$raw
        } else {
            Write-Host "Invalid choice '$raw'." -ForegroundColor Red
        }
    }
    $selected = $projects[$choice]
}

Write-Host "`nTarget: $($selected.Name) [$($selected.Type)]" -ForegroundColor Green
Write-Host "Path:   $($selected.Path)" -ForegroundColor DarkGray

function Resolve-ProjectScript {
    param([string]$ScriptName, [string]$ProjectDir, [string]$FallbackRoot)
    $local = Join-Path $ProjectDir $ScriptName
    if (Test-Path $local) { return $local }
    $shared = Join-Path $FallbackRoot $ScriptName
    if (Test-Path $shared) { return $shared }
    return $null
}

Push-Location $selected.Path
try {
    if ($selected.Type -eq "Flutter") {
        $menu = @()
        if ($selected.HasAndroid) {
            $menu += [PSCustomObject]@{ Key = "android"; Label = "Android (interactive menu)"; Script = "build_android.ps1" }
            $menu += [PSCustomObject]@{ Key = "arm64"; Label = "Android ARM64 APK (+ auto-install)"; Script = "build_install_arm64.ps1" }
            $menu += [PSCustomObject]@{ Key = "split"; Label = "Android Split ABI APKs"; Script = "build_apk_split_abi.ps1" }
            $menu += [PSCustomObject]@{ Key = "apk"; Label = "Android Universal APK"; Script = "build_apk.ps1" }
        }
        if ($selected.HasWindows) {
            $menu += [PSCustomObject]@{ Key = "windows"; Label = "Windows (portable ZIP / installers)"; Script = "build_windows.ps1" }
        }

        if ($menu.Count -eq 0) {
            Write-Host "No Android or Windows platform folder found in $($selected.Name)." -ForegroundColor Yellow
            exit 1
        }

        $pickedAction = $null
        if (-not [string]::IsNullOrWhiteSpace($Action)) {
            $pickedAction = $menu | Where-Object { $_.Key -ieq $Action } | Select-Object -First 1
            if (-not $pickedAction) {
                Write-Host "ERROR: Unknown action '$Action'. Available: $(($menu.Key) -join ', ')" -ForegroundColor Red
                exit 1
            }
        } else {
            Write-Host "`nSelect build action for $($selected.Name):" -ForegroundColor Yellow
            for ($i = 0; $i -lt $menu.Count; $i++) {
                Write-Host "  [$i] $($menu[$i].Label)" -ForegroundColor White
            }
            $actIdx = $null
            while ($null -eq $actIdx) {
                $rawAct = (Read-Host "Enter choice [0-$($menu.Count - 1)] (press Enter for 0)").Trim()
                if ($rawAct -eq "") {
                    $actIdx = 0
                } elseif ($rawAct -match "^\d+$" -and [int]$rawAct -ge 0 -and [int]$rawAct -lt $menu.Count) {
                    $actIdx = [int]$rawAct
                } else {
                    Write-Host "Invalid choice '$rawAct'." -ForegroundColor Red
                }
            }
            $pickedAction = $menu[$actIdx]
        }

        $scriptPath = Resolve-ProjectScript -ScriptName $pickedAction.Script -ProjectDir $selected.Path -FallbackRoot $scriptsRoot
        if (-not $scriptPath) {
            Write-Host "ERROR: Could not find $($pickedAction.Script) in project or $scriptsRoot" -ForegroundColor Red
            exit 1
        }

        & $scriptPath
        exit $LASTEXITCODE
    } else {
        # Kotlin / Gradle project (supports standard Android & KMP composeApp/androidApp)
        $gradlew = if (Test-Path ".\gradlew.bat") { ".\gradlew.bat" } else { "gradle" }

        # Detect ABI / splitAbi Gradle property support across Android & KMP modules
        $gradleFiles = @()
        foreach ($rel in @("app\build.gradle.kts", "app\build.gradle", "composeApp\build.gradle.kts", "composeApp\build.gradle", "androidApp\build.gradle.kts", "androidApp\build.gradle")) {
            if (Test-Path $rel) { $gradleFiles += $rel }
        }
        $gradleText = ($gradleFiles | ForEach-Object { Get-Content $_ -Raw -ErrorAction SilentlyContinue }) -join "`n"
        $supportsTargetAbi = $gradleText -match 'gradleProperty\(["'']targetAbi["'']\)'
        $supportsSplitAbi  = $gradleText -match 'gradleProperty\(["'']splitAbi["'']\)'

        function Select-KotlinMenu {
            param([string]$Title, [array]$Options, [int]$Default = 0)
            Write-Host "`n$Title" -ForegroundColor Yellow
            for ($i = 0; $i -lt $Options.Count; $i++) {
                Write-Host ("  [{0}] {1}" -f $i, $Options[$i].Label) -ForegroundColor White
            }
            while ($true) {
                $raw = (Read-Host "Enter choice [0-$($Options.Count - 1)] (Enter = $Default)").Trim()
                if ($raw -eq "") { return $Options[$Default] }
                if ($raw -match "^\d+$" -and [int]$raw -ge 0 -and [int]$raw -lt $Options.Count) {
                    return $Options[[int]$raw]
                }
                Write-Host "Invalid choice '$raw'." -ForegroundColor Red
            }
        }

        function Invoke-KotlinInstall {
            param([string]$Variant = "release", [bool]$AutoLaunch = $false)
            if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
                Write-Host "ERROR: 'adb' not found on PATH." -ForegroundColor Red
                return 1
            }

            $searchDirs = @(
                "app\build\outputs\apk\$Variant",
                "composeApp\build\outputs\apk\$Variant",
                "androidApp\build\outputs\apk\$Variant",
                "android\app\build\outputs\apk\$Variant"
            )
            $apks = @()
            foreach ($rel in $searchDirs) {
                if (Test-Path $rel) {
                    $apks += @(Get-ChildItem -Path $rel -Filter "*.apk" -File -ErrorAction SilentlyContinue)
                }
            }
            if ($apks.Count -eq 0) {
                $apks = @(Get-ChildItem -Path . -Recurse -Filter "*.apk" -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.FullName -match "\\build\\outputs\\apk\\$Variant\\" })
            }
            $apks = @($apks | Sort-Object LastWriteTime -Descending)

            if ($apks.Count -eq 0) {
                Write-Host "ERROR: No $Variant APK found under build\outputs\apk\$Variant." -ForegroundColor Red
                return 1
            }

            $apk = $apks[0]
            if ($apks.Count -gt 1) {
                Write-Host "`nMultiple $Variant APKs found:" -ForegroundColor Cyan
                for ($i = 0; $i -lt $apks.Count; $i++) {
                    $mb = [math]::Round($apks[$i].Length / 1MB, 1)
                    $ts = $apks[$i].LastWriteTime.ToString("yyyy-MM-dd HH:mm")
                    $tag = if ($i -eq 0) { " [LATEST]" } else { "" }
                    Write-Host ("  [{0}] {1} ({2:N1} MB, {3}){4}" -f $i, $apks[$i].Name, $mb, $ts, $tag)
                }
                $pick = (Read-Host "Select APK [0-$($apks.Count - 1)] (Enter = 0)").Trim()
                if ($pick -match "^\d+$" -and [int]$pick -lt $apks.Count) {
                    $apk = $apks[[int]$pick]
                }
            }

            $deviceLines = @(& adb devices 2>$null | Select-String "\tdevice$")
            $devices = @($deviceLines | ForEach-Object { ($_ -split "\t")[0].Trim() } | Where-Object { $_ })
            if ($devices.Count -eq 0) {
                Write-Host "No connected ADB devices. Run 'wireless' to auto-connect over Wi-Fi or plug in USB." -ForegroundColor Yellow
                return 1
            }

            $targets = @()
            if ($devices.Count -eq 1) {
                $targets = $devices
            } else {
                Write-Host "`nConnected Android devices:" -ForegroundColor Cyan
                for ($i = 0; $i -lt $devices.Count; $i++) {
                    $model = ((& adb -s $devices[$i] shell getprop ro.product.model 2>$null) -join "").Trim()
                    Write-Host ("  [{0}] {1}  ({2})" -f $i, $devices[$i], $model)
                }
                Write-Host "  [A] All connected devices"
                $dRaw = (Read-Host "Select device [0-$($devices.Count - 1) or A] (Enter = 0)").Trim()
                if ($dRaw -ieq "A") { $targets = $devices }
                elseif ($dRaw -eq "") { $targets = @($devices[0]) }
                elseif ($dRaw -match "^\d+$" -and [int]$dRaw -lt $devices.Count) { $targets = @($devices[[int]$dRaw]) }
                else { Write-Host "Invalid selection '$dRaw'." -ForegroundColor Red; return 1 }
            }

            $installApkPath = $apk.FullName
            if ($apk.Name -match '-unsigned\.apk$') {
                $debugKs = Join-Path $env:USERPROFILE ".android\debug.keystore"
                $sdkBtRoot = Join-Path $env:LOCALAPPDATA "Android\Sdk\build-tools"
                $btDir = if (Test-Path $sdkBtRoot) {
                    (Get-ChildItem -Path $sdkBtRoot -Directory | Sort-Object Name -Descending | Select-Object -First 1).FullName
                } else { $null }
                $zipalign = if ($btDir) { Join-Path $btDir "zipalign.exe" } else { $null }
                $apksigner = if ($btDir) { Join-Path $btDir "apksigner.bat" } else { $null }

                if ($debugKs -and (Test-Path $debugKs) -and $zipalign -and (Test-Path $zipalign) -and $apksigner -and (Test-Path $apksigner)) {
                    $alignedApk = $apk.FullName -replace '-unsigned\.apk$', '-aligned.apk'
                    $signedApk  = $apk.FullName -replace '-unsigned\.apk$', '-debugsigned.apk'
                    Write-Host "Unsigned APK detected — auto-signing with debug.keystore..." -ForegroundColor Yellow
                    if (Test-Path $alignedApk) { Remove-Item $alignedApk -Force }
                    & $zipalign -f -p 4 $apk.FullName $alignedApk
                    if ($LASTEXITCODE -eq 0) {
                        & $apksigner sign --ks $debugKs --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android --out $signedApk $alignedApk
                        Remove-Item $alignedApk -Force -ErrorAction SilentlyContinue
                        if ($LASTEXITCODE -eq 0 -and (Test-Path $signedApk)) {
                            $installApkPath = $signedApk
                            Write-Host "Signed -> $(Split-Path $signedApk -Leaf)" -ForegroundColor Green
                        }
                    }
                }
            }

            $okCount = 0
            foreach ($dev in $targets) {
                Write-Host "`nInstalling $(Split-Path $installApkPath -Leaf) to $dev (adb install -r)..." -ForegroundColor Cyan
                & adb -s $dev install -r $installApkPath
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "Installed on $dev" -ForegroundColor Green
                    $okCount++
                } else {
                    Write-Host "FAILED on $dev (exit $LASTEXITCODE)" -ForegroundColor Red
                }
            }
            if ($okCount -eq 0) { return 1 }

            $doLaunch = $AutoLaunch
            if (-not $doLaunch) {
                $ans = (Read-Host "`nLaunch app on installed device(s)? [y/N]").Trim()
                $doLaunch = ($ans -match "^[yY]")
            }
            if ($doLaunch) {
                $pkg = $null
                $aapt = (Get-Command aapt2, aapt -ErrorAction SilentlyContinue | Select-Object -First 1).Source
                if (-not $aapt -and $env:LOCALAPPDATA) {
                    $sdkBt = Join-Path $env:LOCALAPPDATA "Android\Sdk\build-tools"
                    if (Test-Path $sdkBt) {
                        $aapt = (Get-ChildItem -Path $sdkBt -Recurse -Filter "aapt*.exe" -ErrorAction SilentlyContinue |
                            Sort-Object FullName -Descending | Select-Object -First 1).FullName
                    }
                }
                if ($aapt) {
                    $m = & $aapt dump badging $apk.FullName 2>$null | Select-String "package: name='([^']+)'" | Select-Object -First 1
                    if ($m -and $m.Matches.Count -gt 0) { $pkg = $m.Matches[0].Groups[1].Value }
                }
                if ($pkg) {
                    foreach ($dev in $targets) {
                        Write-Host "Launching $pkg on $dev..." -ForegroundColor Cyan
                        & adb -s $dev shell monkey -p $pkg -c android.intent.category.LAUNCHER 1 >$null 2>&1
                    }
                } else {
                    Write-Host "Could not detect applicationId automatically; skipping launch." -ForegroundColor Yellow
                }
            }
            return 0
        }

        # Direct -Action shortcuts (backwards-compatible)
        if (-not [string]::IsNullOrWhiteSpace($Action)) {
            switch ($Action.ToLowerInvariant()) {
                "debug"           { & $gradlew assembleDebug; exit $LASTEXITCODE }
                "release"         { & $gradlew assembleRelease; exit $LASTEXITCODE }
                "arm64"           {
                    $abiArg = if ($supportsTargetAbi) { "-PtargetAbi=arm64-v8a" } else { "-Pandroid.injected.build.abi=arm64-v8a" }
                    & $gradlew assembleRelease $abiArg; exit $LASTEXITCODE
                }
                "split"           {
                    if (-not $supportsSplitAbi) { Write-Host "Note: splitAbi not configured in $($selected.Name)'s build.gradle.kts." -ForegroundColor Yellow }
                    & $gradlew assembleRelease -PsplitAbi=true; exit $LASTEXITCODE
                }
                "install-debug"   { & $gradlew assembleDebug; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; exit (Invoke-KotlinInstall -Variant "debug") }
                "install-release" { & $gradlew assembleRelease; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; exit (Invoke-KotlinInstall -Variant "release") }
                "bundle"          { & $gradlew bundleRelease; exit $LASTEXITCODE }
                "install"         { exit (Invoke-KotlinInstall -Variant "release") }
                "clean"           { & $gradlew clean; exit $LASTEXITCODE }
                default {
                    Write-Host "ERROR: Unknown action '$Action'. Available: debug, release, arm64, split, install-debug, install-release, bundle, install, clean" -ForegroundColor Red
                    exit 1
                }
            }
        }

        # Section 1: Build Mode
        $modeOptions = @(
            [PSCustomObject]@{ Key = "release";       Label = "Release APK" },
            [PSCustomObject]@{ Key = "debug";         Label = "Debug APK" },
            [PSCustomObject]@{ Key = "bundle";        Label = "Release Bundle (AAB)" },
            [PSCustomObject]@{ Key = "install-only";  Label = "Install existing APK only (skip build)" },
            [PSCustomObject]@{ Key = "clean-release"; Label = "Clean + Release APK" },
            [PSCustomObject]@{ Key = "clean";         Label = "Clean project" }
        )
        $mode = Select-KotlinMenu -Title "1) Build Mode for $($selected.Name):" -Options $modeOptions -Default 0

        if ($mode.Key -eq "clean") {
            & $gradlew clean
            exit $LASTEXITCODE
        }

        if ($mode.Key -eq "install-only") {
            $vPick = Select-KotlinMenu -Title "Which APK variant?" -Options @(
                [PSCustomObject]@{ Key = "release"; Label = "Release" },
                [PSCustomObject]@{ Key = "debug";   Label = "Debug" }
            ) -Default 0
            $launchPick = Select-KotlinMenu -Title "After install?" -Options @(
                [PSCustomObject]@{ Key = "install"; Label = "Install only" },
                [PSCustomObject]@{ Key = "launch";  Label = "Install & Launch app" }
            ) -Default 1
            exit (Invoke-KotlinInstall -Variant $vPick.Key -AutoLaunch ($launchPick.Key -eq "launch"))
        }

        # Section 2: Architecture / ABI (for APK builds)
        $gradleArgs = @()
        $variant = if ($mode.Key -eq "debug") { "debug" } else { "release" }

        if ($mode.Key -in @("release", "debug", "clean-release")) {
            $splitHint = if ($supportsSplitAbi) { "supported" } else { "needs splitAbi in Gradle" }
            $armHint   = if ($supportsTargetAbi) { "supported" } else { "best-effort via AGP flag" }
            $abiOptions = @(
                [PSCustomObject]@{ Key = "arm64";     Label = "ARM64 only (arm64-v8a - fastest/smallest, $armHint)" },
                [PSCustomObject]@{ Key = "split";     Label = "Split APKs per ABI ($splitHint)" },
                [PSCustomObject]@{ Key = "universal"; Label = "Universal APK (all ABIs)" },
                [PSCustomObject]@{ Key = "armv7";     Label = "ARMv7 only (armeabi-v7a - older 32-bit)" },
                [PSCustomObject]@{ Key = "x86_64";    Label = "x86_64 only (emulator)" }
            )
            $abi = Select-KotlinMenu -Title "2) Architecture / ABI:" -Options $abiOptions -Default 0

            switch ($abi.Key) {
                "arm64" {
                    if ($supportsTargetAbi) { $gradleArgs += "-PtargetAbi=arm64-v8a" }
                    else { $gradleArgs += "-Pandroid.injected.build.abi=arm64-v8a" }
                }
                "armv7" {
                    if ($supportsTargetAbi) { $gradleArgs += "-PtargetAbi=armeabi-v7a" }
                    else { $gradleArgs += "-Pandroid.injected.build.abi=armeabi-v7a" }
                }
                "x86_64" {
                    if ($supportsTargetAbi) { $gradleArgs += "-PtargetAbi=x86_64" }
                    else { $gradleArgs += "-Pandroid.injected.build.abi=x86_64" }
                }
                "split" {
                    if (-not $supportsSplitAbi) {
                        Write-Host "WARNING: $($selected.Name) doesn't define 'splitAbi' in build.gradle.kts yet — building standard APK." -ForegroundColor Yellow
                    } else {
                        $gradleArgs += "-PsplitAbi=true"
                    }
                }
            }
        }

        # Section 3: Post-build Install & Launch (for APK builds)
        $post = $null
        if ($mode.Key -in @("release", "debug", "clean-release")) {
            $post = Select-KotlinMenu -Title "3) After Build:" -Options @(
                [PSCustomObject]@{ Key = "build-only"; Label = "Build only" },
                [PSCustomObject]@{ Key = "install";    Label = "Install on device (USB or Wireless)" },
                [PSCustomObject]@{ Key = "launch";     Label = "Install & Launch app" }
            ) -Default 0
        }

        # Execute Gradle (force array so PowerShell never splats a single string char-by-char)
        [string[]]$tasks = switch ($mode.Key) {
            "release"       { @("assembleRelease") }
            "debug"         { @("assembleDebug") }
            "clean-release" { @("clean", "assembleRelease") }
            "bundle"        { @("bundleRelease") }
        }
        [string[]]$allGradleArgs = @($tasks) + @($gradleArgs)
        Write-Host "`nRunning: $gradlew $($allGradleArgs -join ' ')" -ForegroundColor Cyan
        & $gradlew $allGradleArgs
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        if ($post -and $post.Key -in @("install", "launch")) {
            exit (Invoke-KotlinInstall -Variant $variant -AutoLaunch ($post.Key -eq "launch"))
        }
        exit 0
    }
} finally {
    Pop-Location
}
