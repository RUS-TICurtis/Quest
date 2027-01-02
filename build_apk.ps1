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

Write-Host "Building Flutter Universal APK ($Flavor / $modeLabel)..." -ForegroundColor Cyan
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

$flutterArgs = @("build", "apk", "--flavor", $Flavor, "--$modeLabel", "--dart-define=FLAVOR=$Flavor")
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

$appName = "Quest"
$targetDir = "build\app\outputs\flutter-apk"
$originalApk = "$targetDir\app-$Flavor-$modeLabel.apk"

if (Test-Path $originalApk) {
    # Remove prior numbered copies inside build/ so stale APKs do not accumulate
    Get-ChildItem -Path $targetDir -Filter "$appName-*.apk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    $buildNum = Get-NextBuildNumber -Platform "android"
    $newApkName = "$appName-$Flavor-$modeLabel-$buildNum.apk"
    $newApkPath = "$targetDir\$newApkName"

    Copy-Item -Path $originalApk -Destination $newApkPath -Force
    $sizeMB = [math]::Round((Get-Item $newApkPath).Length / 1MB, 2)
    Publish-IterativeBuild -SourcePaths @($newApkPath) -CleanupPatterns @("Quest-*.apk", "Quest_*.apk") -PruneOld:$PruneOld

    Write-Host "`n=======================================================" -ForegroundColor Green
    Write-Host "SUCCESS: Universal APK ready! (Build #$buildNum, ${elapsed}s, $sizeMB MB)" -ForegroundColor Green
    Write-Host "Location: $newApkPath" -ForegroundColor White
    Write-Host "=======================================================" -ForegroundColor Green
} else {
    Write-Host "Could not find $originalApk. Make sure the build succeeded." -ForegroundColor Red
    exit 1
}
