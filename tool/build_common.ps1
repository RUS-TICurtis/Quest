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
        [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
        [switch]$Force = $false
    )
    # Disabled by default so simultaneous dev/prod builds never kill each other's
    # active Gradle daemon. Set -Force or $env:QUEST_STOP_GRADLE_DAEMONS=1 to opt in.
    if (-not $Force -and $env:QUEST_STOP_GRADLE_DAEMONS -ne "1") { return }

    $javaProcs = Get-Process -Name java, javaw -ErrorAction SilentlyContinue
    if (-not $javaProcs) { return }

    $gradlew = Join-Path $ProjectRoot "android\gradlew.bat"
    if (Test-Path $gradlew) {
        Write-Host "Stopping stale Gradle daemons ($($javaProcs.Count) java process(es))..." -ForegroundColor DarkGray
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

function Get-PubDepsHash {
    param(
        [string]$ProjectRoot = (Get-Location).Path
    )
    $pubspecYaml = Join-Path $ProjectRoot "pubspec.yaml"
    $pubspecLock = Join-Path $ProjectRoot "pubspec.lock"

    # Hash dependency AND flutter (assets/fonts) sections of pubspec.yaml
    # plus pubspec.lock so asset/font changes always trigger pub get.
    $parts = New-Object System.Collections.Generic.List[string]
    if (Test-Path $pubspecYaml) {
        $lines = Get-Content -Path $pubspecYaml -ErrorAction SilentlyContinue
        $inDeps = $false
        foreach ($line in $lines) {
            if ($line -match '^(dependencies|dev_dependencies|dependency_overrides|flutter):') {
                $inDeps = $true
                $parts.Add($line)
            } elseif ($inDeps -and $line -match '^[A-Za-z_]') {
                $inDeps = $false
            } elseif ($inDeps) {
                $trimmed = $line.TrimEnd()
                if ($trimmed -ne "" -and -not $trimmed.TrimStart().StartsWith('#')) {
                    $parts.Add($trimmed)
                }
            }
        }
    }
    if (Test-Path $pubspecLock) {
        $lockRaw = Get-Content -Path $pubspecLock -Raw -ErrorAction SilentlyContinue
        if ($null -ne $lockRaw) { $parts.Add($lockRaw) }
    }

    $combined = [System.Text.Encoding]::UTF8.GetBytes(($parts -join "`n"))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($combined)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Update-PubDepsHash {
    param(
        [string]$ProjectRoot = (Get-Location).Path
    )
    $dartTool = Join-Path $ProjectRoot ".dart_tool"
    if (-not (Test-Path $dartTool)) {
        New-Item -ItemType Directory -Path $dartTool -Force | Out-Null
    }
    $hashFile = Join-Path $dartTool ".quest_deps_hash"
    $hash = Get-PubDepsHash -ProjectRoot $ProjectRoot
    Set-Content -Path $hashFile -Value $hash -NoNewline -Encoding UTF8
}

function Test-NeedsPubGet {
    param(
        [switch]$DidClean = $false,
        [string]$ProjectRoot = (Get-Location).Path
    )
    if ($DidClean) { return $true }
    $pkgConfig = Join-Path $ProjectRoot ".dart_tool\package_config.json"
    if (-not (Test-Path $pkgConfig)) { return $true }

    $hashFile = Join-Path $ProjectRoot ".dart_tool\.quest_deps_hash"
    $currentHash = Get-PubDepsHash -ProjectRoot $ProjectRoot
    if (Test-Path $hashFile) {
        $savedHash = (Get-Content -Path $hashFile -Raw -ErrorAction SilentlyContinue).Trim()
        if ($savedHash -eq $currentHash) {
            return $false
        }
        return $true
    }

    # First run with hash cache: if package_config.json already exists, trust cached
    # packages and seed the hash file instead of forcing an online redownload.
    Set-Content -Path $hashFile -Value $currentHash -NoNewline -Encoding UTF8
    return $false
}

function Get-NextBuildNumber {
    param(
        [string]$AppName = "Quest",
        [string]$Platform = "",
        [string]$TargetDir = $script:IterativeDevDir
    )

    if (-not (Test-Path $TargetDir)) {
        New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    }

    $safeAppName = ($AppName -replace '[^A-Za-z0-9._-]', '_').Trim()
    if ([string]::IsNullOrWhiteSpace($safeAppName)) { $safeAppName = "Quest" }

    $safePlatform = ($Platform -replace '[^A-Za-z0-9._-]', '_').Trim().ToLowerInvariant()
    $counterSuffix = if ([string]::IsNullOrWhiteSpace($safePlatform)) { $safeAppName } else { "${safeAppName}_${safePlatform}" }
    $counterFile = Join-Path $TargetDir ".build_counter_$counterSuffix"
    $nextNum = 1

    if (Test-Path $counterFile) {
        $raw = (Get-Content -Path $counterFile -Raw -ErrorAction SilentlyContinue).Trim()
        $parsed = 0
        if ([int]::TryParse($raw, [ref]$parsed) -and $parsed -ge 0) {
            $nextNum = $parsed + 1
        }
    } else {
        $existing = Get-ChildItem -Path $TargetDir -ErrorAction SilentlyContinue |
            Where-Object {
                if ($safePlatform -eq "windows") {
                    $_.Name -like "$safeAppName-windows-*"
                } elseif ($safePlatform -eq "android") {
                    ($_.Name -like "$safeAppName-*" -or $_.Name -like "${safeAppName}_*") -and ($_.Extension -in @(".apk", ".aab"))
                } else {
                    $_.Name -like "$safeAppName-*" -or $_.Name -like "${safeAppName}_*"
                }
            }
        $maxFound = 0
        foreach ($item in $existing) {
            if ($item.Name -match '[-_](\d{4,})(?:-[A-Za-z]+)?(?:\.[^.]+)?$') {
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
