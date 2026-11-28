Write-Host '==========================================================' -ForegroundColor Cyan
Write-Host ' Flow Desktop Setup & Launch Assistant' -ForegroundColor Cyan
Write-Host '==========================================================' -ForegroundColor Cyan

# 1. Enable Developer Mode (symlink support required by Flutter Windows)
Write-Host '[1/3] Enabling Windows Developer Mode & Symlink privileges...' -ForegroundColor Yellow
$regPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
if (-not (Test-Path $regPath)) {
    New-Item -Path $regPath -Force | Out-Null
}
Set-ItemProperty -Path $regPath -Name 'AllowDevelopmentWithoutDevLicense' -Type DWord -Value 1 -Force
Set-ItemProperty -Path $regPath -Name 'AllowAllTrustedApps' -Type DWord -Value 1 -Force
Write-Host '[OK] Developer Mode successfully enabled!' -ForegroundColor Green

# 2. Check and Install Visual Studio C++ Tools if needed
Write-Host '[2/3] Checking Visual Studio C++ Compiler...' -ForegroundColor Yellow
$cmakePath = (Get-Command cmake -ErrorAction SilentlyContinue)
$clPath = (Get-Command cl -ErrorAction SilentlyContinue)

if ($cmakePath -and $clPath) {
    Write-Host '[OK] C++ Compiler already installed!' -ForegroundColor Green
} else {
    Write-Host 'Installing Microsoft Visual Studio 2022 Build Tools (Desktop C++ Workload)...' -ForegroundColor Yellow
    Write-Host 'Downloading tools from Microsoft. Please wait...' -ForegroundColor Gray
    
    winget install --id Microsoft.VisualStudio.2022.BuildTools --exact --accept-package-agreements --accept-source-agreements --override '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
    Write-Host '[OK] Visual Studio C++ Tools installation complete!' -ForegroundColor Green
    
    $machinePath = [System.Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [System.Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machinePath;$userPath"
}

# 3. Launch Flow Desktop
Write-Host '[3/3] Launching Flow Windows Desktop App...' -ForegroundColor Cyan
Set-Location 'E:\Projects\Flow'
$releaseExe = 'E:\Projects\Flow\build\windows\x64\runner\Release\flow_todo.exe'

if (Test-Path $releaseExe) {
    Write-Host '[OK] Launching Flow Desktop App...' -ForegroundColor Green
    Start-Process -FilePath $releaseExe
    Write-Host 'Flow Desktop is now running!' -ForegroundColor Green
} else {
    Write-Host 'Compiling and running in debug mode...' -ForegroundColor Yellow
    & 'C:\Users\Deepan\.puro\envs\stable\flutter\bin\flutter.bat' run -d windows
}
