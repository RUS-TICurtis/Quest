param(
    [string]$WorkspacePath = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path,
    [switch]$DryRun = $false,
    [switch]$AllowClosedIde = $false
)

if (-not $AllowClosedIde) {
    $runningIde = Get-Process -Name "Antigravity", "Code", "Code - Insiders" -ErrorAction SilentlyContinue
    if (-not $runningIde) {
        exit 0
    }
}

$queuePath = Join-Path $WorkspacePath ".agents\queue.json"
if (-not (Test-Path $queuePath)) {
    exit 0
}

try {
    $queue = Get-Content -Path $queuePath -Raw | ConvertFrom-Json
} catch {
    Write-Host "Failed to parse $queuePath" -ForegroundColor Red
    exit 1
}

if ($queue.queuePaused -eq $true) {
    exit 0
}

$now = [DateTimeOffset]::UtcNow
$dueItems = @($queue.items | Where-Object {
    ($_.status -eq "pending" -or $_.status -eq "in_progress") -and (
        $null -eq $_.scheduledAfter -or
        [string]::IsNullOrWhiteSpace([string]$_.scheduledAfter) -or
        ([DateTimeOffset]::Parse([string]$_.scheduledAfter) -le $now)
    )
} | Sort-Object order)

if ($dueItems.Count -eq 0) {
    exit 0
}

$nextItem = $dueItems[0]
$runnerMode = if ($queue.runnerMode) { ([string]$queue.runnerMode).ToLower() } else { "ide" }
$preferredIde = if ($queue.preferredIde) { ([string]$queue.preferredIde).ToLower() } else { "antigravity" }
$preferredCli = if ($queue.preferredCli) { ([string]$queue.preferredCli).ToLower() } else { "gemini" }

Write-Host "Due queue item found: [$($nextItem.id)] $($nextItem.title) (mode: $runnerMode)" -ForegroundColor Cyan
if ($DryRun) {
    exit 0
}

if ($runnerMode -eq "headless") {
    $resumePrompt = "Load .agents/skills/agent-task-sequencer/SKILL.md and execute 'resume queue'."
    switch ($preferredCli) {
        "claude" {
            if (Get-Command "claude" -ErrorAction SilentlyContinue) {
                Set-Location $WorkspacePath
                & claude -p $resumePrompt
                exit $LASTEXITCODE
            }
        }
        "opencode" {
            if (Get-Command "opencode" -ErrorAction SilentlyContinue) {
                Set-Location $WorkspacePath
                & opencode run $resumePrompt
                exit $LASTEXITCODE
            }
        }
        default {
            if (Get-Command "gemini" -ErrorAction SilentlyContinue) {
                Set-Location $WorkspacePath
                & gemini -p $resumePrompt
                exit $LASTEXITCODE
            }
        }
    }
    Write-Host "CLI '$preferredCli' not found on PATH; falling back to IDE launch." -ForegroundColor Yellow
}

if ($preferredIde -eq "vscode" -or $preferredIde -eq "code") {
    if (Get-Command "code" -ErrorAction SilentlyContinue) {
        Start-Process -FilePath "code" -ArgumentList "`"$WorkspacePath`""
        exit 0
    }
    Write-Host "VS Code CLI ('code') not found on PATH." -ForegroundColor Red
    exit 1
}

# Default: Antigravity / Antigravity 2.0
$agyCmd = Get-Command "antigravity" -ErrorAction SilentlyContinue
if ($agyCmd) {
    Start-Process -FilePath $agyCmd.Source -ArgumentList "`"$WorkspacePath`""
    exit 0
}
$agyExe = Join-Path $env:LOCALAPPDATA "Programs\Antigravity\Antigravity.exe"
if (Test-Path $agyExe) {
    Start-Process -FilePath $agyExe -ArgumentList "`"$WorkspacePath`""
    exit 0
}
Write-Host "Antigravity executable not found. Add 'antigravity' to PATH or set preferredIde to 'vscode'." -ForegroundColor Red
exit 1
