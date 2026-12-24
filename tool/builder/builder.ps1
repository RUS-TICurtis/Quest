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
        # Kotlin / Gradle project
        $gradlew = if (Test-Path ".\gradlew.bat") { ".\gradlew.bat" } else { "gradle" }
        Write-Host "`nSelect Gradle action for $($selected.Name):" -ForegroundColor Yellow
        Write-Host "  [0] Assemble Debug APK" -ForegroundColor White
        Write-Host "  [1] Assemble Release APK" -ForegroundColor White
        Write-Host "  [2] Assemble Debug + Install on device" -ForegroundColor White
        Write-Host "  [3] Clean project" -ForegroundColor White

        $kIdx = $null
        while ($null -eq $kIdx) {
            $rawK = (Read-Host "Enter choice [0-3] (press Enter for 0)").Trim()
            if ($rawK -eq "") { $kIdx = 0 }
            elseif ($rawK -in @("0", "1", "2", "3")) { $kIdx = [int]$rawK }
            else { Write-Host "Invalid choice '$rawK'." -ForegroundColor Red }
        }

        switch ($kIdx) {
            0 { & $gradlew assembleDebug }
            1 { & $gradlew assembleRelease }
            2 { & $gradlew installDebug }
            3 { & $gradlew clean }
        }
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}
