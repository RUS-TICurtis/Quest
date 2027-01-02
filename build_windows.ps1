param(
    [string]$OutputDir = "build\windows_dist",
    [string]$DefaultInstallDir = "{localappdata}\Programs\Quest",
    [switch]$DebugBuild = $false,
    [switch]$CreateMsix = $false,
    [switch]$CreateExe = $false,
    [switch]$CreateMsi = $false,
    [switch]$Clean = $false,
    [switch]$Offline = $false,
    [switch]$PruneOld = $false,
    [switch]$SkipAnalyze = $false,
    [switch]$SkipChecks = $false,
    [switch]$NonInteractive = $false
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")
$appVersion = Get-PubspecAppVersion

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Windows Prod Build & Package Tool (v$($appVersion.SemVer))" -ForegroundColor Cyan
Write-Host " Flavor: prod (standalone desktop)" -ForegroundColor White
Write-Host " Target Output Directory: $OutputDir" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Cyan

# Desktop ships strictly as standalone prod Release.
# -DebugBuild is permitted only for local unpackaged developer diagnostics.
if ($DebugBuild -and ($CreateMsix -or $CreateExe -or $CreateMsi)) {
    Write-Host "[!] Refusing to package a Debug Windows build into an installer (.exe/.msi/.msix)." -ForegroundColor Red
    Write-Host "    Debug builds depend on non-redistributable CRT DLLs (vcruntime140d/ucrtbased) and must not ship under prod identity." -ForegroundColor Yellow
    exit 1
}

# 1. Package Type Selection (strictly validated; Release prod only)
if (-not $DebugBuild -and -not $CreateMsix -and -not $CreateExe -and -not $CreateMsi) {
    Write-Host "`nSelect build package type:" -ForegroundColor Yellow
    Write-Host "  [0] Portable .zip only (Default)" -ForegroundColor White
    Write-Host "  [1] Portable .zip + Setup .exe (Inno Setup)" -ForegroundColor White
    Write-Host "  [2] Portable .zip + Installer .msi (WiX)" -ForegroundColor White
    Write-Host "  [3] Portable .zip + .msix Package" -ForegroundColor White
    $choice = $null
    while ($null -eq $choice) {
        $rawPkg = (Read-Host "Enter choice [0-3] (press Enter for 0)").Trim()
        if ($rawPkg -eq "" -or $rawPkg -eq "0") {
            $choice = "0"
        } elseif ($rawPkg -in @("1", "2", "3")) {
            $choice = $rawPkg
        } else {
            Write-Host "Invalid choice '$rawPkg'. Enter a number from 0 to 3." -ForegroundColor Red
        }
    }
    switch ($choice) {
        "1" { $CreateExe = $true }
        "2" { $CreateMsi = $true }
        "3" { $CreateMsix = $true }
    }
}

if (-not $NonInteractive -and ($CreateExe -or $CreateMsi) -and $DefaultInstallDir -eq "{localappdata}\Programs\Quest") {
    $customInstallDir = (Read-Host "`nDefault install directory for installer (press Enter for {localappdata}\Programs\Quest)").Trim()
    if ($customInstallDir -ne "") {
        $DefaultInstallDir = $customInstallDir
    }
}

# 3. Pre-build Checks Prompt (matches build_android.ps1)
if (-not $SkipAnalyze -and -not $SkipChecks) {
    $testChoice = (Read-Host "`nRun flutter analyze & unit tests before building? [y/N]").Trim().ToLower()
    if ($testChoice -ne "y" -and $testChoice -ne "yes") {
        $SkipChecks = $true
    }
} else {
    $SkipChecks = $true
}

# Optional Clean
if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

# 1. Codebase Analysis & Tests
if (-not $SkipChecks) {
    Write-Host "`n[1/4] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }
    Write-Host "Code analysis passed with 0 errors!" -ForegroundColor Green

    Write-Host "`n[1b/4] Running Unit Tests (flutter test --no-pub)..." -ForegroundColor Yellow
    flutter test --no-pub
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Tests failed. Fix issues before building." -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "`n[1/4] Skipping pre-build analyze/tests." -ForegroundColor Gray
}

# 2. Build Windows Executable
$buildMode = if ($DebugBuild) { "debug" } else { "release" }
$buildModeTitle = if ($DebugBuild) { "Debug" } else { "Release" }
Write-Host "`n[2/4] Building Windows $buildModeTitle Executable..." -ForegroundColor Yellow

# Guard against stale CMakeCache.txt pointing CMAKE_INSTALL_PREFIX to Program Files
$CMakeCache = "build\windows\x64\CMakeCache.txt"
if (Test-Path $CMakeCache) {
    $CacheText = Get-Content $CMakeCache -Raw
    if ($CacheText -match "CMAKE_INSTALL_PREFIX:PATH=C:/Program Files") {
        Write-Host "Removing stale CMakeCache.txt (Program Files install prefix)..." -ForegroundColor Gray
        Remove-Item -LiteralPath $CMakeCache -Force
    }
}

# Auto-restore local Firebase C++ SDK backup if missing (e.g. after flutter clean)
$sdkTargetDir = "build\windows\x64"
$sdkZipDest = Join-Path $sdkTargetDir "firebase_cpp_sdk_windows_13.11.0.zip"
$sdkExtracted = Join-Path $sdkTargetDir "extracted\firebase_cpp_sdk_windows"
$sdkBackup = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Documents\_Github\secrets\quest\firebase_cpp_sdk_windows_13.11.0.zip"
if (-not (Test-Path $sdkZipDest) -and -not (Test-Path $sdkExtracted) -and (Test-Path $sdkBackup)) {
    Write-Host "Restoring Firebase C++ SDK archive from local backup..." -ForegroundColor DarkGray
    New-Item -ItemType Directory -Path $sdkTargetDir -Force | Out-Null
    Copy-Item -Path $sdkBackup -Destination $sdkZipDest -Force
}

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$flutterArgs = @("build", "windows", "--$buildMode", "--dart-define=FLAVOR=prod")
$needsPubGet = (-not $Offline) -and (Test-NeedsPubGet -DidClean:$Clean)
if (-not $needsPubGet) {
    $flutterArgs += "--no-pub"
    Write-Host "Using cached dependencies (--no-pub)." -ForegroundColor DarkGray
} else {
    Write-Host "Dependencies changed or build directory missing — running pub get." -ForegroundColor DarkGray
}

& flutter @flutterArgs
$stopwatch.Stop()
if ($LASTEXITCODE -eq 0 -and $needsPubGet) {
    Update-PubDepsHash
}
$elapsed = [math]::Round($stopwatch.Elapsed.TotalSeconds, 1)

if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter windows $buildMode build failed after ${elapsed}s!" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 3. Create Custom Output Directory
$RunnerFolder = "build\windows\x64\runner\$buildModeTitle"
if (-not (Test-Path $RunnerFolder)) {
    Write-Host "$buildModeTitle folder not found: $RunnerFolder" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

# Remove prior numbered copies inside build\windows_dist so stale artifacts do not accumulate
Get-ChildItem -Path $OutputDir -Filter "Quest-windows-*" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

$buildNum = Get-NextBuildNumber -Platform "windows"
$PortableFolder = Join-Path $OutputDir "Quest-windows-$buildMode-$buildNum"
if (Test-Path $PortableFolder) {
    Remove-Item $PortableFolder -Recurse -Force
}

Write-Host "`n[3/4] Packaging Standalone Portable App Directory..." -ForegroundColor Yellow
Copy-Item -Path $RunnerFolder -Destination $PortableFolder -Recurse -Force

# Strip large debug symbol files (*.pdb) from distribution folder (saves ~80-120 MB)
$PdbFiles = Get-ChildItem -Path $PortableFolder -Filter "*.pdb" -Recurse
if ($PdbFiles) {
    Write-Host "Stripping $(($PdbFiles.Count)) debug symbol (.pdb) file(s) for slim distribution..." -ForegroundColor Gray
    $PdbFiles | Remove-Item -Force
}

# Calculate Portable Folder Size
$FolderSizeBytes = (Get-ChildItem -Path $PortableFolder -File -Recurse | Measure-Object -Property Length -Sum).Sum
$FolderSizeMB = [math]::Round($FolderSizeBytes / 1MB, 2)
Write-Host "Portable folder created at: $PortableFolder ($FolderSizeMB MB)" -ForegroundColor Green

# 4. Generate Compressed Portable ZIP
$ZipPath = Join-Path $OutputDir "Quest-windows-$buildMode-$buildNum.zip"
if (Test-Path $ZipPath) {
    Remove-Item $ZipPath -Force
}

Write-Host "`n[4/4] Creating Portable ZIP Archive ($ZipPath)..." -ForegroundColor Yellow
Compress-Archive -Path "$PortableFolder\*" -DestinationPath $ZipPath -Force
$ZipSizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
Write-Host "Portable ZIP created successfully ($ZipSizeMB MB)!" -ForegroundColor Green

$iterativeArtifacts = @($ZipPath)

# 5. Optional MSIX Package Generation
if ($CreateMsix) {
    Write-Host "`n[*] Generating Signed/Sideloadable MSIX Package..." -ForegroundColor Yellow
    dart run msix:create
    if ($LASTEXITCODE -eq 0) {
        $MsixSource = Get-ChildItem -Path $RunnerFolder -Filter "*.msix" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($MsixSource) {
            $TargetMsix = Join-Path $OutputDir "Quest-windows-$buildMode-$buildNum.msix"
            Copy-Item -Path $MsixSource.FullName -Destination $TargetMsix -Force
            $MsixSizeMB = [math]::Round((Get-Item $TargetMsix).Length / 1MB, 2)
            Write-Host "MSIX Package ready: $TargetMsix ($MsixSizeMB MB)" -ForegroundColor Green
            $iterativeArtifacts += $TargetMsix
        } else {
            Write-Host "No .msix file found in $RunnerFolder. Portable ZIP remains intact." -ForegroundColor Yellow
        }
    } else {
        Write-Host "MSIX generation encountered an issue. Portable ZIP remains intact." -ForegroundColor Yellow
    }
}

# 6. Optional Inno Setup (.exe) Installer
if ($CreateExe) {
    $Iscc = Get-Command "iscc.exe" -ErrorAction SilentlyContinue
    if (-not $Iscc) {
        $DefaultIscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
        if (Test-Path $DefaultIscc) { $Iscc = Get-Item $DefaultIscc }
    }
    if ($Iscc) {
        Write-Host "`n[*] Generating Windows Setup (.exe) via Inno Setup..." -ForegroundColor Yellow
        $IssPath = Join-Path $OutputDir "quest_setup.iss"
        $AbsPortable = (Resolve-Path $PortableFolder).Path
        $AbsOut = (Resolve-Path $OutputDir).Path
        $ExeBaseName = "Quest-windows-$buildMode-$buildNum-setup"
        @"
[Setup]
AppName=Quest
AppVersion=$($appVersion.SemVer)
DefaultDirName=$DefaultInstallDir
DefaultGroupName=Quest
OutputDir=$AbsOut
OutputBaseFilename=$ExeBaseName
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DisableDirPage=no
DisableProgramGroupPage=no
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "$AbsPortable\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Quest"; Filename: "{app}\Quest.exe"
Name: "{autodesktop}\Quest"; Filename: "{app}\Quest.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Quest.exe"; Description: "Launch Quest"; Flags: nowait postinstall skipifsilent
"@ | Set-Content -Path $IssPath -Encoding UTF8
        & $Iscc.FullName $IssPath
        if ($LASTEXITCODE -eq 0) {
            $ExeOut = Join-Path $OutputDir "$ExeBaseName.exe"
            $ExeSizeMB = [math]::Round((Get-Item $ExeOut).Length / 1MB, 2)
            Write-Host "Setup EXE ready: $ExeOut ($ExeSizeMB MB)" -ForegroundColor Green
            $iterativeArtifacts += $ExeOut
        } else {
            Write-Host "Inno Setup failed. Portable ZIP remains intact." -ForegroundColor Yellow
        }
    } else {
        Write-Host "`n[!] Inno Setup (ISCC.exe) not found. Install Inno Setup 6 to use -CreateExe." -ForegroundColor Yellow
    }
}

# 7. Optional WiX (.msi) Installer
if ($CreateMsi) {
    $Wix = Get-Command "wix.exe" -ErrorAction SilentlyContinue
    if ($Wix) {
        Write-Host "`n[*] Generating Windows Installer (.msi) via WiX..." -ForegroundColor Yellow
        $msiFolderName = Split-Path -Path $DefaultInstallDir -Leaf
        if ([string]::IsNullOrWhiteSpace($msiFolderName) -or $msiFolderName -match '^[{}]') {
            $msiFolderName = "Quest"
        }
        if ($DefaultInstallDir -ne "{localappdata}\Programs\Quest" -and $DefaultInstallDir -ne "{autopf}\Quest") {
            Write-Host "[!] Note: WiX MSI installs per-machine under ProgramFiles64Folder\$msiFolderName (use Inno Setup [1] for per-user installs without UAC)." -ForegroundColor Yellow
        }
        $WxsPath = Join-Path $OutputDir "Quest.wxs"
        $MsiOut = Join-Path $OutputDir "Quest-windows-$buildMode-$buildNum.msi"
        $AbsPortable = (Resolve-Path $PortableFolder).Path
        @"
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="Quest" Manufacturer="Quest" Version="$($appVersion.MsiVersion)" UpgradeCode="8E7B2C4A-9F1D-4C6B-A123-456789ABCDEF">
    <StandardDirectory Id="ProgramFiles64Folder">
      <Directory Id="INSTALLFOLDER" Name="$msiFolderName" />
    </StandardDirectory>
    <Feature Id="Main">
      <Files Directory="INSTALLFOLDER" Include="$AbsPortable\**" />
    </Feature>
  </Package>
</Wix>
"@ | Set-Content -Path $WxsPath -Encoding UTF8
        & $Wix.FullName build $WxsPath -o $MsiOut
        if ($LASTEXITCODE -eq 0) {
            $MsiSizeMB = [math]::Round((Get-Item $MsiOut).Length / 1MB, 2)
            Write-Host "MSI Installer ready: $MsiOut ($MsiSizeMB MB)" -ForegroundColor Green
            $iterativeArtifacts += $MsiOut
        } else {
            Write-Host "WiX MSI build failed. Portable ZIP remains intact." -ForegroundColor Yellow
        }
    } else {
        Write-Host "`n[!] WiX Toolset (wix.exe v5+) not found. Install WiX v5+ to use -CreateMsi." -ForegroundColor Yellow
    }
}

Publish-IterativeBuild -SourcePaths $iterativeArtifacts -CleanupPatterns @("Quest-windows-*.zip", "Quest-windows-*.exe", "Quest-windows-*.msi", "Quest-windows-*.msix") -PruneOld:$PruneOld

Write-Host "`n=======================================================" -ForegroundColor Green
Write-Host "WINDOWS BUILD & PACKAGING COMPLETE! (Build #$buildNum, ${elapsed}s)" -ForegroundColor Green
Write-Host "1. $buildModeTitle EXE:  $RunnerFolder\Quest.exe" -ForegroundColor White
Write-Host "2. Portable Folder:   $PortableFolder ($FolderSizeMB MB)" -ForegroundColor White
Write-Host "3. Portable ZIP:      $ZipPath ($ZipSizeMB MB)" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Green
