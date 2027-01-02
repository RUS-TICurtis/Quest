param(
    [switch]$release = $true,
    [switch]$DebugBuild = $false,
    [switch]$Offline = $false,
    [switch]$PruneOld = $false,
    [string]$Flavor = "prod"
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")
Set-AndroidJavaHome

$isRelease = $release -and (-not $DebugBuild)
$modeLabel = if ($isRelease) { "release" } else { "debug" }

Write-Host "Building Flutter Split APKs ($Flavor / $modeLabel)..." -ForegroundColor Cyan
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

$flutterArgs = @("build", "apk", "--flavor", $Flavor, "--$modeLabel", "--split-per-abi", "--dart-define=FLAVOR=$Flavor")
if ($isRelease) {
    $flutterArgs += "--obfuscate", "--split-debug-info=build/symbols/android/$Flavor"
}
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

$appName = "Quest"
$targetDir = "build\app\outputs\flutter-apk"
$generatedApks = Get-ChildItem -Path $targetDir -Filter "app-*-$Flavor-$modeLabel.apk" -ErrorAction SilentlyContinue
if (-not $generatedApks) {
    $generatedApks = Get-ChildItem -Path $targetDir -Filter "app-$Flavor-*-$modeLabel.apk" -ErrorAction SilentlyContinue
}

if ($generatedApks.Count -gt 0) {
    # Remove prior numbered copies inside build/ so stale APKs do not accumulate
    Get-ChildItem -Path $targetDir -Filter "$appName-*.apk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    $buildNum = Get-NextBuildNumber -Platform "android"
    $renamedApks = @()

    Write-Host "`n=======================================================" -ForegroundColor Green
    Write-Host "SUCCESS: Split APKs ready! (Build #$buildNum, ${elapsed}s)" -ForegroundColor Green

    foreach ($apk in $generatedApks) {
        $newName = ($apk.Name -replace '^app-', "$appName-") -replace '\.apk$', "-$buildNum.apk"
        $newApkPath = Join-Path $targetDir $newName
        Copy-Item -Path $apk.FullName -Destination $newApkPath -Force
        $sizeMB = [math]::Round((Get-Item $newApkPath).Length / 1MB, 2)
        $renamedApks += $newApkPath
        Write-Host "Location: $newApkPath ($sizeMB MB)" -ForegroundColor White
    }

    Publish-IterativeBuild -SourcePaths $renamedApks -CleanupPatterns @("Quest-*.apk", "Quest_*.apk") -PruneOld:$PruneOld
    Write-Host "=======================================================" -ForegroundColor Green
} else {
    Write-Host "Could not find any split APKs for mode '$modeLabel'. Make sure the build succeeded." -ForegroundColor Red
    exit 1
}
