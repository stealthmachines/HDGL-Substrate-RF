# Install-Stick.ps1: one command makes your own rfOS stick, from GitHub, on Windows.
#
#   irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-x/tools/road/Install-Stick.ps1 | iex
#
# Everything is fetched by default; to choose, give the names after it:
#
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-x/tools/road/Install-Stick.ps1))) -Skip wifi,wifi-aux
#   ... -Only exe,templeos      ... -Yes (no questions)
#
# It fetches this version's library list (release/LIBRARY.txt) and its build
# (build/gate9r-t.zip) from this same branch, checks the build against the
# SHA-256 in the list, unpacks it into Downloads\rfos-stick-gate9r-t and runs
# Burn-Stick.ps1 there. Burn-Stick lists what can go onto the stick, all
# ticked (the programs, TempleOS, the wifi pack, every ISO in the library);
# what you leave ticked and is not in the folder yet it fetches and checks,
# so running this again brings the folder from any state to the one chosen.
# Burn-Stick asks for administrator rights, lists the USB
# sticks and asks which one: everything on that stick is replaced.
# Your stick gets a key of its own, new and private (a copy goes to Documents\rfOS key).
# It is never an admin key: the ark's admin is the one built into this rfOS.
# No third-party code: Windows' own PowerShell only.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
param([string[]]$Skip, [string[]]$Only, [switch]$Yes)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$base = 'https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-x'   # the library list from gate9r-x on (it lists Analog QEMU 2.0); the build is still gate9r-t's
$dir = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\rfos-stick-gate9r-t'
New-Item -ItemType Directory -Force $dir | Out-Null
"Fetching release/LIBRARY.txt"
Invoke-WebRequest -UseBasicParsing -Uri "$base/release/LIBRARY.txt" -OutFile (Join-Path $dir 'LIBRARY.txt')
$b = Get-Content -LiteralPath (Join-Path $dir 'LIBRARY.txt') | Where-Object { $_ -match '^build\s' } | Select-Object -First 1
$f = $b.Trim() -split '\s+'
$have = Join-Path $dir 'build.sha'                # the build this folder holds: fetched again when the version's changed
if (-not (Test-Path -LiteralPath (Join-Path $dir 'Burn-Stick.ps1')) -or -not @(Get-ChildItem -LiteralPath $dir -Filter '*_full.img') -or
    -not (Test-Path -LiteralPath $have) -or (Get-Content -LiteralPath $have -Raw).Trim() -ne $f[2]) {
    $out = Join-Path $dir (Split-Path $f[1] -Leaf)
    "Fetching $($f[1])"
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$($f[1])" -OutFile $out
    $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $out).Hash.ToLower()
    if ($got -ne $f[2]) { throw "$($f[1]) is not this version's file (SHA-256 $got). Nothing was written to any stick." }
    Expand-Archive -LiteralPath $out -DestinationPath $dir -Force
    Remove-Item -LiteralPath $out
    Set-Content -LiteralPath $have -Value $f[2]
}
"Checked and unpacked in $dir"
$a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $dir 'Burn-Stick.ps1'))
if ($Skip) { $a += @('-Skip', ($Skip -join ',')) }
if ($Only) { $a += @('-Only', ($Only -join ',')) }
if ($Yes) { $a += '-Yes' }
& powershell @a
