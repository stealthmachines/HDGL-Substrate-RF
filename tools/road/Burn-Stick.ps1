# Burn-Stick.ps1: makes the rfOS stick in one step, from Windows. The stick
# then shows in Windows (and Linux, macOS) as a normal thumb drive named RFOS,
# with rfos-self.exe at the top and the folders ISOs and Files, while rfOS
# lives underneath it in its own space:
#
#   LBA 0 .. 8 GB    rfOS's own space: the image (rfOS, its modules, the store,
#                    the key sector 81900), TempleOS V5.03 at LBA 81920, the
#                    rider list at LBA 4190208, riders from 2 GB (saves, fetch)
#   8 GB .. the end  the normal drive: exFAT, RFOS, formatted by Windows itself
#
# A file copied into ISOs or Files is a rider in place: rfOS finds it at its own
# sectors, so there is one copy. Double-click rfos-self.exe on the drive for
# rfOS, the wormhole (F5), an ISO from the drive (F6) and drag-and-drop.
# Everything on the stick is replaced. The stick's key goes into rfOS's own
# space (sector 81900) and never shows as a file on the drive:
#   no -Key       a key of your own is made here, new and private, and a copy is
#                 kept in Documents\rfOS key (give it as -Key to make the stick
#                 again with the same key). It is never an admin key: this rfOS
#                 takes only the admin key built into it (ZCHG.org's) as the
#                 ark's admin, and every stick, yours too, checks that itself.
#   -Key <file>   that key (32 bytes), e.g. the copy kept from before
#
#   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1 [-Key <file.key>] [-Image <img>] [-Iso <TempleOS ISO>] [-Level 1|2|3]
#   -Level: how much goes onto the drive (asked when not given; 2 if Enter):
#     1 minimal    rfOS and your key (TempleOS in rfOS's own space, as always)
#     2 standard   also rfos-self.exe, READ-ME, a copy of TempleOS in ISOs (so
#                  rfos-self's F6 finds it), and in more: rfos-self for Linux,
#                  its source, ovcli, the Alpine drivers
#     3 full       also the wifi pack and its aux drivers (wifi.pack,
#                  wifi-aux.tar.xz), when they are beside this script
#   Whatever a level wants and is not here is named at the end (Windows
#   Defender can quarantine rfos-self.exe or ovcli.exe: a false positive)
#   -Target <file>: lay out rfOS's part and the table in a file (for trying it; no drive is formatted)
#
# No third-party code. Needs Administrator for a stick.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
param([string]$Key, [string]$Image, [string]$Iso, [string]$Target, [string]$Level)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
if (-not $Image) { $Image = @(Get-ChildItem -LiteralPath $here -Filter '*_full.img' | Sort-Object LastWriteTime -Descending)[0].FullName }
if (-not $Iso) { $Iso = @(Get-ChildItem -LiteralPath $here -Filter 'TempleOS*.ISO')[0].FullName }
if (-not $Image -or -not (Test-Path -LiteralPath $Image)) { throw "No rfOS image (*_full.img) beside this script. Nothing was written." }
if (-not $Iso -or -not (Test-Path -LiteralPath $Iso)) { throw "No TempleOS ISO beside this script. Nothing was written." }
$REND = 16777216L                                   # rfOS's own space ends at 8 GB (sectors)
if (-not $Target -and $Level -notin '1', '2', '3') {
    'How much goes onto the stick?'
    '  1  minimal:  rfOS and your key'
    '  2  standard: also rfos-self.exe, TempleOS in ISOs, rfos-self for Linux, its source, the drivers'
    '  3  full:     also the wifi pack and its aux drivers (when they are beside this script)'
    $Level = (Read-Host 'Type 1, 2 or 3 (Enter: 2)').Trim()
    if ($Level -notin '1', '2', '3') { $Level = '2' }
}

if (-not $Target -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`"", '-Image', "`"$Image`"", '-Iso', "`"$Iso`"", '-Level', $Level)
    if ($Key) { $a += @('-Key', "`"$Key`"") }
    Start-Process powershell -Verb RunAs -ArgumentList $a
    return
}
$imgB = [IO.File]::ReadAllBytes($Image)
$isoB = [IO.File]::ReadAllBytes($Iso)
if ($imgB.Length -ne 81920 * 512) { throw "$Image is $($imgB.Length) bytes; this version's image is $(81920 * 512). Nothing was written." }
if ([Text.Encoding]::ASCII.GetString($isoB, 32769, 5) -ne 'CD001') { throw "$Iso is not an ISO. Nothing was written." }
if ($isoB.Length % 512) { $pad = New-Object byte[] ($isoB.Length + 512 - $isoB.Length % 512); $isoB.CopyTo($pad, 0); $isoB = $pad }
if ($Key) {
    $kb = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Key.Trim('"', ' ')).ProviderPath)
    if ($kb.Length -ne 32) { throw "$Key has $($kb.Length) bytes; a key has 32. Nothing was written." }
    $made = $null
} else {
    # a key of your own: 32 bytes from Windows' own random source, kept before anything is written
    $kb = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($kb); $rng.Dispose()
    $kd = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'rfOS key'
    New-Item -ItemType Directory -Force $kd | Out-Null
    $made = Join-Path $kd ("rfos-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".key")
    [IO.File]::WriteAllBytes($made, $kb)
}
$ks = New-Object byte[] 512; [Text.Encoding]::ASCII.GetBytes('RFOSKEY1').CopyTo($ks, 0); $kb.CopyTo($ks, 8)
[Array]::Copy($ks, 0, $imgB, 81900 * 512, 512)

if ($Target) {
    $s = [IO.File]::Open($Target, 'OpenOrCreate', 'ReadWrite')
    if ($s.Length -lt ($REND + 2097152L) * 512) { $s.SetLength(($REND + 2097152L) * 512) }
    $total = [long]($s.Length / 512); $what = $Target; $n = $null
} else {
    $u = @(Get-Disk | Where-Object BusType -eq USB)
    if (-not $u) { throw 'Put the USB stick in first.' }
    $u | ForEach-Object { "$($_.Number)  $($_.FriendlyName)  $([math]::Round($_.Size / 1e9)) GB" } | Out-Host
    $n = Read-Host 'Everything on it will be gone. Type its number'
    $k = $u | Where-Object { "$($_.Number)" -eq $n }
    if (-not $k) { if ($made) { Remove-Item -LiteralPath $made }; 'Nothing written.'; return }
    if ($k.Size -lt ($REND + 2097152L) * 512) { throw 'That stick is smaller than 9 GB: too small for rfOS and a drive. Nothing written.' }
    if ($k.PartitionStyle -ne 'RAW') { Clear-Disk -Number $k.Number -RemoveData -RemoveOEM -Confirm:$false }
    $w = Add-Type -PassThru -Name W -MemberDefinition '[DllImport("kernel32",SetLastError=true,CharSet=CharSet.Unicode)]public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string a,uint b,uint c,IntPtr d,uint e,uint f,IntPtr g);'
    $h = $w::CreateFile("\\.\PhysicalDrive$($k.Number)", 3221225472, 3, 0, 3, 0, 0)
    if ($h.IsInvalid) { throw 'Windows would not open the stick.' }
    $s = New-Object IO.FileStream($h, [IO.FileAccess]3, 512)
    $total = [long]($k.Size / 512); $what = "$($k.FriendlyName) (disk $($k.Number))"
}
# the table: entry 1 the normal drive (exFAT, type 0x07) from 8 GB to the end,
# entry 2 rfOS's own space (type 0xDA, active: the BIOS boots it), as boot/mbr.asm has it
$dn = [long]([math]::Floor(($total - $REND) / 2048) * 2048)
$t = New-Object byte[] 64
$e1 = [byte[]](0x00, 0xFE, 0xFF, 0xFF, 0x07, 0xFE, 0xFF, 0xFF); $e1.CopyTo($t, 0)
[BitConverter]::GetBytes([uint32]$REND).CopyTo($t, 8); [BitConverter]::GetBytes([uint32]$dn).CopyTo($t, 12)
$e2 = [byte[]](0x80, 0x00, 0x02, 0x00, 0xDA, 0xFE, 0xFF, 0xFF); $e2.CopyTo($t, 16)
[BitConverter]::GetBytes([uint32]1).CopyTo($t, 24); [BitConverter]::GetBytes([uint32]($REND - 1)).CopyTo($t, 28)
[Array]::Copy($t, 0, $imgB, 446, 64)

function Put($at, [byte[]]$b, $name) {
    for ($o = 0; $o -lt $b.Length; $o += 1MB) {
        $m = [math]::Min(1MB, $b.Length - $o)
        [void]$s.Seek($at + $o, 'Begin'); $s.Write($b, $o, $m)
        Write-Progress -Activity "Writing $name" -PercentComplete ([int](100 * ($o + $m) / $b.Length))
    }
    $s.Flush()
    $r = New-Object byte[] $b.Length
    [void]$s.Seek($at, 'Begin'); $got = 0
    while ($got -lt $b.Length) { $c = $s.Read($r, $got, $b.Length - $got); if ($c -le 0) { break }; $got += $c }
    $sha = [Security.Cryptography.SHA256]::Create()
    if ([BitConverter]::ToString($sha.ComputeHash($r)) -ne [BitConverter]::ToString($sha.ComputeHash($b))) { throw "$name does not read back the same. The stick is not ready." }
    "$name written and read back identical"
}
try {
    Put 0 $imgB 'rfOS (the image, with the table)'
    Put (81920L * 512) $isoB 'TempleOS V5.03 (LBA 81920)'
    $list = New-Object byte[] 4096
    [Text.Encoding]::ASCII.GetBytes("ISOS on this stick: name, first LBA, bytes`n").CopyTo($list, 0)
    Put (4190208L * 512) $list 'the empty rider list (LBA 4190208)'
    Put ($REND * 512) (New-Object byte[] 1MB) 'a clean start for the drive'
} finally { $s.Close() }
if ($Target) { ""; "rfOS's part and the table are in $Target. (No drive was formatted: that is done on a stick.)"; if ($made) { "Its key (your own, not an admin key): $made" }; return }

# the normal drive: Windows formats it itself, then the program and the folders go on it
Update-Disk -Number $n
Start-Sleep -Seconds 2
$p = Get-Partition -DiskNumber $n | Where-Object { $_.Offset -eq $REND * 512 }
if (-not $p) { throw 'Windows did not see the drive part. rfOS is on the stick, but the drive is not made.' }
$v = $p | Format-Volume -FileSystem exFAT -NewFileSystemLabel RFOS -Confirm:$false
if (-not $p.DriveLetter -or $p.DriveLetter -eq [char]0) { $p | Add-PartitionAccessPath -AssignDriveLetter; $p = Get-Partition -DiskNumber $n -PartitionNumber $p.PartitionNumber }
$d = "$($p.DriveLetter):\"
New-Item -ItemType Directory -Force "$d\ISOs", "$d\Files", "$d\more" | Out-Null
# what the level wants: file beside this script -> folder on the drive
$plan = @()
if ($Level -ge '2') {
    $plan += @(@('rfos-self.exe', '.'), @('READ-ME.txt', '.'), @((Split-Path -Leaf $Iso), 'ISOs'),
               @('rfos-self-linux-x86_64', 'more'), @('rfos-self-src', 'more'), @('ovcli.exe', 'more'), @('alpine-drivers.tar.xz', 'more'))
}
if ($Level -ge '3') { $plan += @(@('wifi.pack', 'ISOs'), @('wifi-aux.tar.xz', 'more')) }
$missing = @()
foreach ($e in $plan) {
    $src = if ($e[0] -eq (Split-Path -Leaf $Iso)) { $Iso } else { Join-Path $here $e[0] }
    if (Test-Path -LiteralPath $src) { Copy-Item -Recurse -LiteralPath $src -Destination (Join-Path $d $e[1]); "  $($e[0]) -> $(Join-Path $d $e[1])" }
    else { $missing += $e[0] }
}
""
if ($missing) {
    "Not beside this script, so not on the stick: $($missing -join ', ')."
    if ($missing -contains 'rfos-self.exe' -or $missing -contains 'ovcli.exe') { "  (Windows Defender may have quarantined it as Wacatac.B!ml: a false positive on small unsigned programs. Windows Security > Protection history can restore it.)" }
    if ($missing -contains 'wifi.pack') { "  (The wifi pack is a rider outside the zip: put wifi.pack and wifi-aux.tar.xz beside this script for level 3.)" }
}
"The stick is ready: $what. It opens in Windows as $d (RFOS)."
"Double-click rfos-self.exe on it: rfOS, F5 the wormhole, F6 an ISO from the ISOs folder, drag files onto the window."
"Or start a computer from it the BIOS (legacy) way."
if ($made) { "Your own key is on the stick, in rfOS's part, and a copy is in $made. Keep it private: whoever holds it is you in the ark. It is not an admin key." }
else { "The key $Key is on the stick, in rfOS's part: whoever holds the stick holds that key." }
