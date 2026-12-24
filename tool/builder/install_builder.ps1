param(
    [string]$BuildRoot = "",
    [string]$ScriptsRoot = ""
)

$builderHome = Join-Path $env:USERPROFILE ".builder"
if (-not (Test-Path $builderHome)) {
    New-Item -ItemType Directory -Path $builderHome -Force | Out-Null
}

if ([string]::IsNullOrWhiteSpace($BuildRoot)) {
    $defaultRoot = Join-Path $env:USERPROFILE "Documents\_Github"
    $BuildRoot = $defaultRoot
}
if ([string]::IsNullOrWhiteSpace($ScriptsRoot)) {
    # tool\builder\install_builder.ps1 -> repo root is 2 levels up
    $ScriptsRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
}

Write-Host "Installing global 'builder' to: $builderHome" -ForegroundColor Cyan
Write-Host "  BUILD_ROOT:   $BuildRoot" -ForegroundColor White
Write-Host "  Scripts Root: $ScriptsRoot" -ForegroundColor White

foreach ($file in @("builder.ps1", "builder.cmd", "builder")) {
    $src = Join-Path $PSScriptRoot $file
    $dst = Join-Path $builderHome $file
    Copy-Item -Path $src -Destination $dst -Force
}

$config = [ordered]@{
    buildRoot   = $BuildRoot
    scriptsRoot = $ScriptsRoot
} | ConvertTo-Json
Set-Content -Path (Join-Path $builderHome "config.json") -Value $config -Encoding UTF8

# Set BUILD_ROOT user env var (idempotent)
[Environment]::SetEnvironmentVariable("BUILD_ROOT", $BuildRoot, "User")
$env:BUILD_ROOT = $BuildRoot

# Add ~/.builder to User PATH (idempotent)
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$pathParts = @()
if (-not [string]::IsNullOrWhiteSpace($userPath)) {
    $pathParts = @($userPath -split ';' | Where-Object { $_ -ne "" })
}

$alreadyInPath = $pathParts | Where-Object { $_.TrimEnd('\') -ieq $builderHome.TrimEnd('\') }
if (-not $alreadyInPath) {
    $pathParts += $builderHome
    [Environment]::SetEnvironmentVariable("Path", ($pathParts -join ';'), "User")
    Write-Host "Added '$builderHome' to User PATH." -ForegroundColor Green
} else {
    Write-Host "'$builderHome' is already on User PATH." -ForegroundColor DarkGray
}

if (($env:PATH -split ';') -notcontains $builderHome) {
    $env:PATH = "$builderHome;$env:PATH"
}

Write-Host "`nDone! Open a new terminal (PowerShell, CMD, or Git Bash) and run:" -ForegroundColor Green
Write-Host "  builder          (interactive project & target picker)" -ForegroundColor White
Write-Host "  builder -List    (list discovered Flutter & Kotlin projects)" -ForegroundColor White
Write-Host "  builder quest    (jump directly to Quest)" -ForegroundColor White
