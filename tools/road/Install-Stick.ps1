# Install-Stick.ps1: one command makes your own rfOS stick, from GitHub, on Windows.
#
#   irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-m/tools/road/Install-Stick.ps1 | iex
#
# It fetches this version's build (build/gate9r-m.zip) and the TempleOS V5.03 ISO
# (release/TempleOS-V5.03.ISO.zip) from this same branch, checks both against the
# SHA-256 written below, unpacks them into Downloads\rfos-stick-gate9r-m and runs
# Burn-Stick.ps1 there. Burn-Stick asks for administrator rights, lists the USB
# sticks and asks which one: everything on that stick is replaced.
# Your stick gets a key of its own, new and private (a copy goes to Documents\rfOS key).
# It is never an admin key: the ark's admin is the one built into this rfOS.
# No third-party code: Windows' own PowerShell only.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$base = 'https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-m'
$want = @{
    'build/gate9r-m.zip'             = 'f50b61fef7a23469544f4baabeee67b42e624f9c218f8a0491d2676f5a5bd5e9'
    'release/TempleOS-V5.03.ISO.zip' = '3bd8e0ba743c10a7d299f6a24f8cd687b887f5ef6be04aecbd246e3c89b5373a'
}
$dir = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\rfos-stick-gate9r-m'
New-Item -ItemType Directory -Force $dir | Out-Null
foreach ($f in $want.Keys) {
    $out = Join-Path $dir (Split-Path $f -Leaf)
    "Fetching $f"
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$f" -OutFile $out
    $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $out).Hash.ToLower()
    if ($got -ne $want[$f]) { throw "$f is not this version's file (SHA-256 $got). Nothing was written to any stick." }
    Expand-Archive -LiteralPath $out -DestinationPath $dir -Force
    Remove-Item -LiteralPath $out
}
"Checked and unpacked in $dir"
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'Burn-Stick.ps1')
