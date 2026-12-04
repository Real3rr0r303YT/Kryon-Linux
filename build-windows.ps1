# Builds the Kryon Linux ISO on Windows inside a WSL 2 Artix Linux environment.
# Usage (normal PowerShell, in the repository folder):
#   powershell -ExecutionPolicy Bypass -File .\build-windows.ps1
param(
    [string]$Distro = "KryonBuild",
    [string]$InstallDir = "$env:LOCALAPPDATA\KryonBuild",
    [string]$ImageTag = "base"
)
$ErrorActionPreference = "Stop"
$RepoDir = $PSScriptRoot

function Write-Step($Text) { Write-Host "`n==> $Text" -ForegroundColor Cyan }

# 1. WSL itself
wsl.exe --status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "WSL is not installed. Open PowerShell as Administrator, run:" -ForegroundColor Yellow
    Write-Host "    wsl --install --no-distribution"
    Write-Host "then restart Windows and run this script again."
    exit 1
}

# 2. Artix build environment (official artixlinux/artixlinux container image)
$registered = (wsl.exe -l -q) -replace "`0", "" | ForEach-Object { $_.Trim() }
if ($registered -notcontains $Distro) {
    Write-Step "Downloading the Artix Linux image ($ImageTag)"
    $cache = Join-Path $RepoDir "out\cache"
    New-Item -ItemType Directory -Force $cache | Out-Null
    $repo = "artixlinux/artixlinux"
    $token = (Invoke-RestMethod "https://auth.docker.io/token?service=registry.docker.io&scope=repository:${repo}:pull").token
    $headers = @{
        Authorization = "Bearer $token"
        Accept = "application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json"
    }
    $manifest = Invoke-RestMethod -Headers $headers "https://registry-1.docker.io/v2/$repo/manifests/$ImageTag"
    $layers = @()
    $i = 0
    foreach ($layer in $manifest.layers) {
        $file = Join-Path $cache ("layer{0}.tar.gz" -f $i)
        Write-Host ("  layer {0}: {1:N0} MB" -f $i, ($layer.size / 1MB))
        Invoke-WebRequest -Headers @{ Authorization = "Bearer $token" } -OutFile $file `
            "https://registry-1.docker.io/v2/$repo/blobs/$($layer.digest)"
        $hash = (Get-FileHash -Algorithm SHA256 $file).Hash.ToLower()
        if ("sha256:$hash" -ne $layer.digest) { throw "Checksum mismatch for layer $i" }
        $layers += $file
        $i++
    }

    Write-Step "Importing $Distro into WSL"
    New-Item -ItemType Directory -Force $InstallDir | Out-Null
    wsl.exe --import $Distro $InstallDir $layers[0] --version 2
    if ($LASTEXITCODE -ne 0) { throw "wsl --import failed" }
    for ($n = 1; $n -lt $layers.Count; $n++) {
        $wslPath = (wsl.exe -d $Distro -u root -- wslpath -a ($layers[$n] -replace '\\', '/')).Trim()
        wsl.exe -d $Distro -u root -- tar -xzpf $wslPath -C /
    }
}

# 3. Build
Write-Step "Building Kryon Linux inside $Distro (this takes a while)"
$repoWsl = (wsl.exe -d $Distro -u root -- wslpath -a ($RepoDir -replace '\\', '/')).Trim()
wsl.exe -d $Distro -u root -- bash "$repoWsl/build.sh"
if ($LASTEXITCODE -ne 0) { throw "Build failed (see output above)" }

Write-Step "ISO is in $RepoDir\out"
Get-ChildItem (Join-Path $RepoDir "out") -Filter *.iso | Format-Table Name, @{n="Size (GB)"; e={"{0:N2}" -f ($_.Length / 1GB)}}
