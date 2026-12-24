# Shared build helpers and _iterative_development sync for Quest build scripts.

$desktopPath = [Environment]::GetFolderPath("Desktop")
if ([string]::IsNullOrWhiteSpace($desktopPath)) {
    $script:IterativeDevDir = Join-Path (Split-Path $PSScriptRoot -Parent) "build\iterative_dev"
} else {
    $script:IterativeDevDir = Join-Path $desktopPath "_iterative_development"
}

function Set-AndroidJavaHome {
    $studioJbr = "C:\Program Files\Android\Android Studio\jbr"
    if (Test-Path $studioJbr) {
        $env:JAVA_HOME = $studioJbr
        $env:PATH = "$studioJbr\bin;$env:PATH"
    }
}

function Stop-StaleGradleDaemons {
    param(
        [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent)
    )
    $javaProcs = Get-Process -Name java, javaw -ErrorAction SilentlyContinue
    if (-not $javaProcs) { return }

    $gradlew = Join-Path $ProjectRoot "android\gradlew.bat"
    if (Test-Path $gradlew) {
        Write-Host "Stopping stale Gradle daemons ($($javaProcs.Count) java process(es)) to prevent Windows file locks..." -ForegroundColor DarkGray
        & $gradlew --stop 2>&1 | Out-Null
        Start-Sleep -Milliseconds 500
    }
}

function Get-PubspecAppVersion {
    param(
        [string]$PubspecPath = (Join-Path (Split-Path $PSScriptRoot -Parent) "pubspec.yaml")
    )
    $semVer = "1.0.0"
    $full = "1.0.0+1"
    if (Test-Path $PubspecPath) {
        $match = Select-String -Path $PubspecPath -Pattern '^\s*version:\s*([^\s#]+)' | Select-Object -First 1
        if ($match) {
            $full = $match.Matches[0].Groups[1].Value.Trim()
            $semVer = ($full -split '\+')[0]
        }
    }
    $parts = @($semVer -split '\.')
    while ($parts.Count -lt 3) { $parts += "0" }
    $msiVer = "$($parts[0]).$($parts[1]).$($parts[2]).0"
    return @{
        Full       = $full
        SemVer     = $semVer
        MsiVersion = $msiVer
    }
}

function Test-NeedsPubGet {
    param(
        [switch]$DidClean = $false,
        [string]$ProjectRoot = (Get-Location).Path
    )
    if ($DidClean) { return $true }
    $buildDir = Join-Path $ProjectRoot "build"
    $pkgConfig = Join-Path $ProjectRoot ".dart_tool\package_config.json"
    $pubspecYaml = Join-Path $ProjectRoot "pubspec.yaml"
    $pubspecLock = Join-Path $ProjectRoot "pubspec.lock"

    if (-not (Test-Path $buildDir)) { return $true }
    if (-not (Test-Path $pkgConfig)) { return $true }

    $pkgTime = (Get-Item $pkgConfig).LastWriteTimeUtc
    if ((Test-Path $pubspecYaml) -and (Get-Item $pubspecYaml).LastWriteTimeUtc -gt $pkgTime) {
        return $true
    }
    if ((Test-Path $pubspecLock) -and (Get-Item $pubspecLock).LastWriteTimeUtc -gt $pkgTime) {
        return $true
    }
    return $false
}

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
        [string]$TargetDir = $script:IterativeDevDir,
        [switch]$PruneOld = $false
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    if ($PruneOld) {
        Remove-IterativeArtifacts -CleanupPatterns $CleanupPatterns -TargetDir $TargetDir
    }

    foreach ($src in $SourcePaths) {
        if (Test-Path $src) {
            $name = Split-Path -Path $src -Leaf
            $dest = Join-Path $TargetDir $name
            Copy-Item -Path $src -Destination $dest -Recurse -Force
            Write-Host "Copied to _iterative_development: $dest" -ForegroundColor Cyan
        }
    }
}
