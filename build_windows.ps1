param(
    [string]$OutputDir = "build\windows_dist",
    [switch]$DebugBuild = $false,
    [switch]$CreateMsix = $false,
    [switch]$CreateExe = $false,
    [switch]$CreateMsi = $false,
    [switch]$Clean = $false,
    [switch]$SkipAnalyze = $false
)

. (Join-Path $PSScriptRoot "tool\build_common.ps1")

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Windows Release & Package Builder" -ForegroundColor Cyan
Write-Host " Target Output Directory: $OutputDir" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Cyan

if (-not $CreateMsix -and -not $CreateExe -and -not $CreateMsi) {
    Write-Host "`nSelect build package type:" -ForegroundColor Yellow
    Write-Host "  [0] Portable .zip only (Default)" -ForegroundColor White
    Write-Host "  [1] Portable .zip + Setup .exe (Inno Setup)" -ForegroundColor White
    Write-Host "  [2] Portable .zip + Installer .msi (WiX)" -ForegroundColor White
    Write-Host "  [3] Portable .zip + .msix Package" -ForegroundColor White
    $choice = Read-Host "Enter choice [0-3] (press Enter for 0)"
    switch ($choice.Trim()) {
        "1" { $CreateExe = $true }
        "2" { $CreateMsi = $true }
        "3" { $CreateMsix = $true }
        default { }
    }
}

# Optional Clean
if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
}

# 1. Codebase Analysis
if (-not $SkipAnalyze) {
    Write-Host "`n[1/4] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }
    Write-Host "Code analysis passed with 0 errors!" -ForegroundColor Green
} else {
    Write-Host "`n[1/4] Skipping flutter analyze (-SkipAnalyze set)." -ForegroundColor Gray
}

# 2. Build Windows Executable
$buildMode = if ($DebugBuild) { "debug" } else { "release" }
$buildModeTitle = if ($DebugBuild) { "Debug" } else { "Release" }
Write-Host "`n[2/4] Building Windows $buildModeTitle Executable..." -ForegroundColor Yellow

# Workaround for agora_rtc_engine Windows CMake symlink extraction bug:
# Resolve CMAKE_CURRENT_SOURCE_DIR via REAL_PATH in DownloadSDK.cmake if needed.
$AgoraDownloadCmake = "windows\flutter\ephemeral\.plugin_symlinks\agora_rtc_engine\windows\cmake\DownloadSDK.cmake"
if (Test-Path $AgoraDownloadCmake) {
    $CmakeContent = Get-Content $AgoraDownloadCmake -Raw
    if ($CmakeContent -notmatch "REAL_CURRENT_SOURCE_DIR") {
        Write-Host "Patching agora_rtc_engine DownloadSDK.cmake for Windows symlink safety..." -ForegroundColor Gray
        $CmakeContent = $CmakeContent -replace 'set\(IRIS_DOWNLOAD_PATH "\$\{CMAKE_CURRENT_SOURCE_DIR\}/third_party/iris"\)', "file(REAL_PATH `"`${CMAKE_CURRENT_SOURCE_DIR}`" REAL_CURRENT_SOURCE_DIR)`nset(IRIS_DOWNLOAD_PATH `"`${REAL_CURRENT_SOURCE_DIR}/third_party/iris`")"
        $CmakeContent = $CmakeContent -replace 'set\(NATIVE_DOWNLOAD_PATH "\$\{CMAKE_CURRENT_SOURCE_DIR\}/third_party/native"\)', 'set(NATIVE_DOWNLOAD_PATH "${REAL_CURRENT_SOURCE_DIR}/third_party/native")'
        Set-Content -Path $AgoraDownloadCmake -Value $CmakeContent -NoNewline
    }
}

# Guard against stale CMakeCache.txt pointing CMAKE_INSTALL_PREFIX to Program Files
$CMakeCache = "build\windows\x64\CMakeCache.txt"
if (Test-Path $CMakeCache) {
    $CacheText = Get-Content $CMakeCache -Raw
    if ($CacheText -match "CMAKE_INSTALL_PREFIX:PATH=C:/Program Files") {
        Write-Host "Removing stale CMakeCache.txt (Program Files install prefix)..." -ForegroundColor Gray
        Remove-Item -LiteralPath $CMakeCache -Force
    }
}

if ($DebugBuild) {
    flutter build windows --debug
} else {
    flutter build windows --release
}
if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter windows $buildMode build failed!" -ForegroundColor Red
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

$buildNum = Get-NextBuildNumber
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

# Strip unused Agora optional AI/beauty/extension DLLs (~37+ MB saved; core RTC audio/video remains intact)
$UnusedAgoraDlls = @(
    "libagora_lip_sync_extension.dll",
    "libagora_clear_vision_extension.dll",
    "libagora_spatial_audio_extension.dll",
    "libagora_ai_noise_suppression_extension.dll",
    "libagora_ai_noise_suppression_ll_extension.dll",
    "libagora_face_capture_extension.dll",
    "libagora_segmentation_extension.dll",
    "libagora_ai_echo_cancellation_extension.dll",
    "libagora_ai_echo_cancellation_ll_extension.dll",
    "libagora_video_av1_encoder_extension.dll",
    "libagora_audio_beauty_extension.dll",
    "libagora_content_inspect_extension.dll",
    "libagora_video_quality_analyzer_extension.dll",
    "libagora_face_detection_extension.dll",
    "libagora_screen_capture_extension.dll"
)
$RemovedAgora = 0
foreach ($dll in $UnusedAgoraDlls) {
    $dllPath = Join-Path $PortableFolder $dll
    if (Test-Path $dllPath) {
        Remove-Item -LiteralPath $dllPath -Force
        $RemovedAgora++
    }
}
if ($RemovedAgora -gt 0) {
    Write-Host "Stripped $RemovedAgora unused Agora extension DLL(s) for slim distribution." -ForegroundColor Gray
}

# Calculate Portable Folder Size
$FolderSizeBytes = (Get-ChildItem -Path $PortableFolder -Recurse | Measure-Object -Property Length -Sum).Sum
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
        $MsixSource = Get-ChildItem -Path "build\windows\x64\runner\Release" -Filter "*.msix" | Select-Object -First 1
        if ($MsixSource) {
            $TargetMsix = Join-Path $OutputDir $MsixSource.Name
            Copy-Item -Path $MsixSource.FullName -Destination $TargetMsix -Force
            $MsixSizeMB = [math]::Round((Get-Item $TargetMsix).Length / 1MB, 2)
            Write-Host "MSIX Package ready: $TargetMsix ($MsixSizeMB MB)" -ForegroundColor Green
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
        @"
[Setup]
AppName=Quest
AppVersion=1.0.0
DefaultDirName={autopf}\Quest
DefaultGroupName=Quest
OutputDir=$AbsOut
OutputBaseFilename=Quest_Setup_x64
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible

[Files]
Source: "$AbsPortable\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Quest"; Filename: "{app}\Quest.exe"
Name: "{autodesktop}\Quest"; Filename: "{app}\Quest.exe"

[Run]
Filename: "{app}\Quest.exe"; Description: "Launch Quest"; Flags: nowait postinstall skipifsilent
"@ | Set-Content -Path $IssPath -Encoding UTF8
        & $Iscc.FullName $IssPath
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Setup EXE ready: $(Join-Path $OutputDir 'Quest_Setup_x64.exe')" -ForegroundColor Green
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
        $WxsPath = Join-Path $OutputDir "Quest.wxs"
        $MsiOut = Join-Path $OutputDir "Quest_x64.msi"
        $AbsPortable = (Resolve-Path $PortableFolder).Path
        @"
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="Quest" Manufacturer="Quest" Version="1.0.0.0" UpgradeCode="8E7B2C4A-9F1D-4C6B-A123-456789ABCDEF">
    <StandardDirectory Id="ProgramFiles64Folder">
      <Directory Id="INSTALLFOLDER" Name="Quest" />
    </StandardDirectory>
    <Feature Id="Main">
      <Files Directory="INSTALLFOLDER" Include="$AbsPortable\**" />
    </Feature>
  </Package>
</Wix>
"@ | Set-Content -Path $WxsPath -Encoding UTF8
        & $Wix.FullName build $WxsPath -o $MsiOut
        if ($LASTEXITCODE -eq 0) {
            Write-Host "MSI Installer ready: $MsiOut" -ForegroundColor Green
        } else {
            Write-Host "WiX MSI build failed. Portable ZIP remains intact." -ForegroundColor Yellow
        }
    } else {
        Write-Host "`n[!] WiX Toolset (wix.exe v4+) not found. Install WiX v4+ to use -CreateMsi." -ForegroundColor Yellow
    }
}

Publish-IterativeBuild -SourcePaths $iterativeArtifacts -CleanupPatterns @("Quest-windows-*.zip")

Write-Host "`n=======================================================" -ForegroundColor Green
Write-Host "WINDOWS BUILD & PACKAGING COMPLETE! (Build #$buildNum)" -ForegroundColor Green
Write-Host "1. $buildModeTitle EXE:  $RunnerFolder\Quest.exe" -ForegroundColor White
Write-Host "2. Portable Folder:   $PortableFolder ($FolderSizeMB MB)" -ForegroundColor White
Write-Host "3. Portable ZIP:      $ZipPath ($ZipSizeMB MB)" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Green
