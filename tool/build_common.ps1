# Shared build numbering and _iterative_development sync helpers for Quest build scripts.

$script:IterativeDevDir = "C:\Users\Curtis\Desktop\_iterative_development"

function Get-NextBuildNumber {
    param(
        [string]$TargetDir = $script:IterativeDevDir
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    $counterFile = Join-Path $TargetDir ".build_counter"
    $nextNum = 1

    if (Test-Path $counterFile) {
        $raw = (Get-Content -Path $counterFile -Raw -ErrorAction SilentlyContinue).Trim()
        $parsed = 0
        if ([int]::TryParse($raw, [ref]$parsed) -and $parsed -ge 0) {
            $nextNum = $parsed + 1
        }
    } else {
        # Seed from any existing numbered artifacts if counter file doesn't exist yet
        $existing = Get-ChildItem -Path $TargetDir -ErrorAction SilentlyContinue
        $maxFound = 0
        foreach ($item in $existing) {
            if ($item.Name -match '-(\d{4,})(?:\.[^.]+)?$') {
                $val = [int]$Matches[1]
                if ($val -gt $maxFound) { $maxFound = $val }
            }
        }
        $nextNum = $maxFound + 1
    }

    Set-Content -Path $counterFile -Value $nextNum -NoNewline -Encoding UTF8
    return $nextNum.ToString("D4")
}

function Clear-IterativeDevFolder {
    param(
        [string]$TargetDir = $script:IterativeDevDir
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
        return
    }

    $items = Get-ChildItem -Path $TargetDir -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne ".build_counter" }

    foreach ($item in $items) {
        Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Publish-IterativeBuild {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$SourcePaths,
        [string]$TargetDir = $script:IterativeDevDir
    )

    Clear-IterativeDevFolder -TargetDir $TargetDir

    foreach ($src in $SourcePaths) {
        if (Test-Path $src) {
            $name = Split-Path -Path $src -Leaf
            $dest = Join-Path $TargetDir $name
            Copy-Item -Path $src -Destination $dest -Recurse -Force
            Write-Host "Copied to _iterative_development: $dest" -ForegroundColor Cyan
        }
    }
}
