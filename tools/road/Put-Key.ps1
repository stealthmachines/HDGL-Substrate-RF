# Put-Key.ps1: puts your admin.key into an rfOS image, on your own computer,
# so that `wormhole` in rfOS is you, the ark's admin. Nothing is sent anywhere.
#
#   powershell -ExecutionPolicy Bypass -File .\Put-Key.ps1 <path to admin.key>
#
# The key then sits unencrypted in the image and on the stick made from it:
# whoever holds that stick holds your key. `-Remove` takes it out of the image.
param([string]$Key, [string]$Image = "$PSScriptRoot\rfos-road.img", [switch]$Remove)
$ErrorActionPreference = 'Stop'
$at = 81900 * 512
if (-not (Test-Path -LiteralPath $Image)) { throw "No image at $Image" }
$Image = (Resolve-Path -LiteralPath $Image).ProviderPath
$sector = New-Object byte[] 512
if (-not $Remove) {
    if (-not $Key) { $Key = Read-Host 'Where is admin.key? (for example E:\admin.key)' }
    $Key = $Key.Trim('"', ' ')
    if (-not (Test-Path -LiteralPath $Key)) { throw "No file at $Key" }
    $k = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Key).ProviderPath)
    if ($k.Length -ne 32) { throw "$Key has $($k.Length) bytes; an admin key has 32. Nothing was written." }
    [Text.Encoding]::ASCII.GetBytes('RFOSKEY1').CopyTo($sector, 0)
    $k.CopyTo($sector, 8)
}
$f = [IO.File]::Open($Image, 'Open', 'ReadWrite')
try {
    if ($f.Length -lt $at + 512) { throw "$Image is too short to be this image. Nothing was written." }
    $old = New-Object byte[] 512
    [void]$f.Seek($at, 'Begin'); [void]$f.Read($old, 0, 512)
    $mark = [Text.Encoding]::ASCII.GetString($old, 0, 8)
    if ($mark -ne 'RFOSKEY1' -and ($old | Where-Object { $_ -ne 0 })) { throw "Something else is at the key's place. Nothing was written." }
    [void]$f.Seek($at, 'Begin'); $f.Write($sector, 0, 512); $f.Flush()
    [void]$f.Seek($at, 'Begin'); [void]$f.Read($old, 0, 512)
    for ($i = 0; $i -lt 512; $i++) { if ($old[$i] -ne $sector[$i]) { throw 'The image did not keep what was written.' } }
} finally { $f.Close() }
if ($Remove) { 'The key is out of the image.' } else { 'Your key is in the image. Now write the image with Rufus.' }
