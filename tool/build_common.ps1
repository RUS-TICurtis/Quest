# Shared build numbering and _iterative_development sync helpers for Quest build scripts.

$script:IterativeDevDir = "C:\Users\Curtis\Desktop\_iterative_development"

function Get-NextBuildNumber {
    param(
        [string]$AppName = "Quest",
        [string]$TargetDir = $script:IterativeDevDir
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    $safeAppName = ($AppName -replace '[^A-Za-z0-9._-]', '_').Trim()
    if ([string]::IsNullOrWhiteSpace($safeAppName)) { $safeAppName = "Quest" }

    $counterFile = Join-Path $TargetDir ".build_counter_$safeAppName"
    $nextNum = 1

    if (Test-Path $counterFile) {
        $raw = (Get-Content -Path $counterFile -Raw -ErrorAction SilentlyContinue).Trim()
        $parsed = 0
        if ([int]::TryParse($raw, [ref]$parsed) -and $parsed -ge 0) {
            $nextNum = $parsed + 1
        }
    } else {
        # Seed only from existing artifacts belonging to this app if counter file doesn't exist yet
        $existing = Get-ChildItem -Path $TargetDir -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like "$safeAppName-*" -or $_.Name -like "${safeAppName}_*" }
        $maxFound = 0
        foreach ($item in $existing) {
            if ($item.Name -match '[-_](\d{4,})(?:\.[^.]+)?$') {
                $val = [int]$Matches[1]
                if ($val -gt $maxFound) { $maxFound = $val }
            }
        }
        $nextNum = $maxFound + 1
    }

    Set-Content -Path $counterFile -Value $nextNum -NoNewline -Encoding UTF8
    return $nextNum.ToString("D4")
}

function Remove-IterativeArtifacts {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$CleanupPatterns,
        [string]$TargetDir = $script:IterativeDevDir
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
        return
    }

    $seen = @{}
    foreach ($pattern in $CleanupPatterns) {
        if ([string]::IsNullOrWhiteSpace($pattern)) { continue }
        $matches = Get-ChildItem -Path $TargetDir -Filter $pattern -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike ".build_counter*" }

        foreach ($item in $matches) {
            if (-not $seen.ContainsKey($item.FullName)) {
                $seen[$item.FullName] = $true
                Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "Removed previous build from _iterative_development: $($item.Name)" -ForegroundColor DarkGray
            }
        }
    }
}

function Publish-IterativeBuild {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$SourcePaths,
        [Parameter(Mandatory = $true)]
        [string[]]$CleanupPatterns,
        [string]$TargetDir = $script:IterativeDevDir
    )

    Remove-IterativeArtifacts -CleanupPatterns $CleanupPatterns -TargetDir $TargetDir

    foreach ($src in $SourcePaths) {
        if (Test-Path $src) {
            $name = Split-Path -Path $src -Leaf
            $dest = Join-Path $TargetDir $name
            Copy-Item -Path $src -Destination $dest -Recurse -Force
            Write-Host "Copied to _iterative_development: $dest" -ForegroundColor Cyan
        }
    }
}
