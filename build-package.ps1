$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$publishDir = Join-Path $root "publish"

Write-Host "1) Building Frontend PWA into backend/PrintServer.Api/wwwroot..." -ForegroundColor Cyan
Push-Location (Join-Path $root "frontend")
npm run build:server
if ($LASTEXITCODE -ne 0) { throw "Frontend build failed" }
Pop-Location

Write-Host "2) Publishing single-file self-contained ChapYar.exe (win-x64)..." -ForegroundColor Cyan
if (Test-Path $publishDir) { Remove-Item $publishDir -Recurse -Force }
dotnet publish (Join-Path $root "backend\PrintServer.Api\PrintServer.Api.csproj") `
    -c Release `
    -r win-x64 `
    --self-contained true `
    -p:PublishSingleFile=true `
    -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:EnableCompressionInSingleFile=true `
    -p:DebugType=none `
    -p:DebugSymbols=false `
    -o $publishDir
if ($LASTEXITCODE -ne 0) { throw "Backend publish failed" }

Write-Host "3) Copying Windows Service install/uninstall scripts..." -ForegroundColor Cyan
Copy-Item (Join-Path $root "deploy\install-service.ps1") $publishDir -Force
Copy-Item (Join-Path $root "deploy\uninstall-service.ps1") $publishDir -Force

# Remove loose wwwroot (already embedded inside ChapYar.exe) and unnecessary dev/pdb files
foreach ($unneeded in @("wwwroot", "libSkiaSharp.pdb", "appsettings.Development.json", "web.config", "ChapYar.staticwebassets.endpoints.json")) {
    $p = Join-Path $publishDir $unneeded
    if (Test-Path $p) { Remove-Item $p -Recurse -Force }
}

Write-Host ""
Write-Host "=== پکیج نهایی آماده است! ===" -ForegroundColor Green
Get-ChildItem $publishDir | Select-Object Name, @{Name="SizeMB";Expression={[math]::Round($_.Length/1MB, 2)}} | Format-Table -AutoSize
