$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$name = 'nn-1a298aa575a0.nnue'
$dir = Join-Path $PSScriptRoot '..\assets\nnue'
$target = Join-Path $dir $name
New-Item -ItemType Directory -Force $dir | Out-Null
if (Test-Path $target) {
    $hash = (Get-FileHash $target -Algorithm SHA256).Hash.Substring(0, 12).ToLower()
    if ("nn-$hash.nnue" -eq $name) { Write-Host "OK: $name"; exit 0 }
}
Invoke-WebRequest -UseBasicParsing -TimeoutSec 900 "https://github.com/official-stockfish/networks/raw/master/$name" -OutFile $target
$hash = (Get-FileHash $target -Algorithm SHA256).Hash.Substring(0, 12).ToLower()
if ("nn-$hash.nnue" -ne $name) { Remove-Item $target; throw "Hash mismatch: $hash" }
Write-Host "Downloaded: $name"
