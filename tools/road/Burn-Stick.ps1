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
#   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1 [-Key <file.key>] [-Image <img>] [-Iso <TempleOS ISO>] [-Skip <names>] [-Only <names>] [-Yes]
#   What goes onto the drive is asked as a list, everything ticked; type the
#   numbers to untick or tick again, Enter when it is right. -Skip / -Only
#   choose by name instead (exe, readme, linux, source, ovcli, drivers,
#   templeos, wifi, wifi-aux, an ISO's file name), -Yes takes it without asking.
#   Whatever is ticked and not in this folder (never fetched, or quarantined
#   by Windows Defender as Wacatac.B!ml, a false positive on small unsigned
#   programs) is fetched again from the library (LIBRARY.txt beside this
#   script: release/LIBRARY.txt of this version) and checked against its
#   SHA-256 first, so the folder comes to the state chosen from any state.
#   The ISO library: every ISO in the library, and any you put in the isos
#   folder beside this script, is offered for the drive's ISOs folder.
#   -Target <file>: lay out rfOS's part and the table in a file (for trying it; no drive is formatted)
#
# No third-party code. Needs Administrator for a stick.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
param([string]$Key, [string]$Image, [string]$Iso, [string]$Target, [string[]]$Skip, [string[]]$Only, [switch]$Yes)
$ErrorActionPreference = 'Stop'
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $Skip = @($Skip | ForEach-Object { $_ -split ',' } | Where-Object { $_ })   # -File hands a list as one word
$here = $PSScriptRoot
$REND = 16777216L                                   # rfOS's own space ends at 8 GB (sectors)

# the library: name, repo path, SHA-256, file it gives, where on the drive, what
$lib = @(); $base = $null
$mirror = @()
if (Test-Path -LiteralPath "$here\LIBRARY.txt") {
    foreach ($l in Get-Content -LiteralPath "$here\LIBRARY.txt") {
        $f = $l.Trim() -split '\s+', 6
        if ($f[0] -eq 'base') { $base = $f[1] }
        elseif ($f[0] -eq 'mirror' -and $f.Count -ge 3) { $mirror += ,@($f[1], $f[2]) }   # mirror  first-address  same-files-at
        elseif ($f.Count -ge 5 -and $f[0] -notlike '#*') { $lib += [pscustomobject]@{ Name = $f[0]; Path = $f[1]; Sha = $f[2]; File = $f[3]; To = $f[4]; What = $f[5] } }
    }
}
function Get-Url($u, $to) {                           # the address first; failing that, each mirror whose first
    try { Invoke-WebRequest -UseBasicParsing -Uri $u -OutFile $to; return } catch { $err = $_ }   #   address it starts
    foreach ($m in $mirror) {                         #   with (every file is checked by size and SHA-256
        if ($u.StartsWith($m[0])) {                   #   after, so a mirror can't slip in anything different)
            '    not there: trying ' + $m[1]
            try { Invoke-WebRequest -UseBasicParsing -Uri ($m[1] + $u.Substring($m[0].Length)) -OutFile $to; return } catch { $err = $_ } } }
    throw $err
}
function Get-Lib($e) {                                # fetch one library entry into this folder, checked first
    if ($e.Path -eq '-') { return "  $($e.Name): bring your own: put $($e.File) in this folder (SHA-256 $($e.Sha))" }
    if (-not $base) { return "  $($e.Name): no library list here (LIBRARY.txt), so it cannot be fetched" }
    $tmp = Join-Path $here ('fetch-' + (Split-Path -Leaf $e.Path))
    "  fetching $($e.Path)"
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $url = if ($e.Path -match '^https://') { $e.Path } else { "$base/$($e.Path)" }   # a full address: another shelf (josefkulovany.com)
    if ($url -like '*.recipe') {                          # a shelf recipe: the pack is put together from the
        $root = $url -replace '/packs/[^/]+$', ''         #   shelf's files, each one checked, then the whole
        $rc = "$tmp.recipe"; $part = "$tmp.part"       #   pack against the library's SHA-256 below
        Get-Url $url $rc
        $out = [IO.File]::Create($tmp)
        try { foreach ($r in (Get-Content -LiteralPath $rc | Where-Object { $_ -and $_ -notlike '#*' })) {
            $h, $n, $rel = $r.Trim() -split ' ', 3
            Get-Url "$root/$($rel -replace ' ', '%20')" $part
            if ((Get-Item -LiteralPath $part).Length -ne [int64]$n -or (Get-FileHash -Algorithm SHA256 -LiteralPath $part).Hash.ToLower() -ne $h) {
                throw "shelf file $rel is not the recipe's. Nothing was written to any stick." }
            $b = [IO.File]::ReadAllBytes($part); $out.Write($b, 0, $b.Length) } }
        catch { $out.Close(); Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; throw }   # no half pack left behind
        finally { $out.Close(); Remove-Item -LiteralPath $rc, $part -ErrorAction SilentlyContinue }
    }
    else { Get-Url $url $tmp }
    $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $tmp).Hash.ToLower()
    if ($got -ne $e.Sha) { Remove-Item -LiteralPath $tmp; throw "$($e.Path) is not this version's file (SHA-256 $got). Nothing was written to any stick." }
    if ($tmp -like '*.zip' -and $e.File -notlike '*.zip') {                            # unpacked beside this script, all but
        $x = Join-Path $here 'fetch-unpack'               #   the script itself: the burner that
        Expand-Archive -LiteralPath $tmp -DestinationPath $x -Force   # runs is the one used (the
        Remove-Item -LiteralPath $tmp                     #   build's older copy put the 0xDA table
        Get-ChildItem -LiteralPath $x | Where-Object Name -ne (Split-Path -Leaf $PSCommandPath) |   # back, 12-28)
            Copy-Item -Destination $here -Recurse -Force
        Remove-Item -LiteralPath $x -Recurse -Force
    }
    else { Move-Item -Force -LiteralPath $tmp -Destination (Join-Path $here $e.File) }
}
# what can go onto the drive: the build's own files, then the library's, then the isos folder's
$pick = @(
    [pscustomobject]@{ Key = 'exe';      File = 'rfos-self.exe';          To = '.';    From = 'build'; What = 'rfos-self for Windows: rfOS, the wormhole, ISOs, drag and drop' }
    [pscustomobject]@{ Key = 'readme';   File = 'READ-ME.txt';            To = '.';    From = 'build'; What = 'READ-ME' }
    [pscustomobject]@{ Key = 'linux';    File = 'rfos-self-linux-x86_64'; To = 'more'; From = 'build'; What = 'rfos-self for Linux' }
    [pscustomobject]@{ Key = 'source';   File = 'rfos-self-src';          To = 'more'; From = 'build'; What = "rfos-self's source" }
    [pscustomobject]@{ Key = 'ovcli';    File = 'ovcli.exe';              To = 'more'; From = 'build'; What = 'ovcli, the hatch client' }
    [pscustomobject]@{ Key = 'drivers';  File = 'alpine-drivers.tar.xz';  To = 'more'; From = 'build'; What = 'the Alpine drivers' }
)
foreach ($e in $lib | Where-Object { $_.File -ne '-' }) { $pick += [pscustomobject]@{ Key = $e.Name; File = $e.File; To = $e.To; From = $e.Name; What = $e.What } }
if (Test-Path -LiteralPath "$here\isos") {
    foreach ($i in Get-ChildItem -LiteralPath "$here\isos" -File) { $pick += [pscustomobject]@{ Key = $i.Name; File = "isos\$($i.Name)"; To = 'ISOs'; From = $null; What = 'from your isos folder' } }
}
$on = @{}
foreach ($e in $pick) { $on[$e.Key] = (-not $Only -or $Only -contains $e.Key) -and -not ($Skip -contains $e.Key) }
if (-not $Yes) {
    while ($true) {
        ''; 'What goes onto the stick:'
        for ($i = 0; $i -lt $pick.Count; $i++) {
            $e = $pick[$i]
            $st = if (Test-Path -LiteralPath (Join-Path $here $e.File)) { 'here' } elseif ($e.From -and ($lib | Where-Object Name -eq $e.From).Path -eq '-') { 'bring' } elseif ($e.From) { 'to fetch' } else { 'missing' }
            '  {0,2} [{1}] {2,-24} {3,-9} {4}' -f ($i + 1), $(if ($on[$e.Key]) { 'x' } else { ' ' }), $e.Key, $st, $e.What
        }
        $r = (Read-Host 'Numbers to switch (e.g. 3 5), Enter when it is right').Trim()
        if (-not $r) { break }
        foreach ($t in $r -split '[\s,]+') { $k = 0; if ([int]::TryParse($t, [ref]$k) -and $k -ge 1 -and $k -le $pick.Count) { $kk = $pick[$k - 1].Key; $on[$kk] = -not $on[$kk] } }
    }
}
# the folder to the state chosen: whatever is ticked and not here is fetched (TempleOS always: rfOS's own space holds it)
$need = @($pick | Where-Object { $on[$_.Key] -and $_.From -and -not (Test-Path -LiteralPath (Join-Path $here $_.File)) } | ForEach-Object From)
if (-not @(Get-ChildItem -LiteralPath $here -Filter 'TempleOS*.ISO')) { $need += 'templeos' }
if (-not @(Get-ChildItem -LiteralPath $here -Filter '*_full.img')) { $need += 'build' }
foreach ($n in $need | Select-Object -Unique) { $e = $lib | Where-Object Name -eq $n; if ($e) { Get-Lib $e } else { "  $n is not in the library list" } }
if (-not $Image) { $Image = @(Get-ChildItem -LiteralPath $here -Filter '*_full.img' | Sort-Object LastWriteTime -Descending)[0].FullName }
if (-not $Iso) { $Iso = @(Get-ChildItem -LiteralPath $here -Filter 'TempleOS*.ISO')[0].FullName }
if (-not $Image -or -not (Test-Path -LiteralPath $Image)) { throw "No rfOS image (*_full.img) beside this script. Nothing was written." }
if (-not $Iso -or -not (Test-Path -LiteralPath $Iso)) { throw "No TempleOS ISO beside this script. Nothing was written." }
$chosen = @($pick | Where-Object { $on[$_.Key] } | ForEach-Object Key)

if (-not $Target -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`"", '-Image', "`"$Image`"", '-Iso', "`"$Iso`"", '-Yes')
    if ($chosen) { $a += @('-Only', (($chosen | ForEach-Object { "`"$_`"" }) -join ',')) } else { $a += @('-Only', 'none') }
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
# the table: one entry, the normal drive (exFAT, type 0x07) from 8 GB to the
# end, marked active so the BIOS takes the stick for a hard disk and runs
# sector 0 (boot/mbr.asm loads rfOS by fixed LBA: no entry is read). rfOS's
# own space (LBA 0 .. 8 GB) is listed in no entry: an entry for it (0xDA)
# was one Windows gave a letter and offered to format, every time the stick
# went in (Josef 2026-12-28). Its sectors are where they always were; the
# identity reads sector 0's table as boot/mbr.asm's own (emerge.asm), so it
# is unchanged.
$dn = [long]([math]::Floor(($total - $REND) / 2048) * 2048)
$t = New-Object byte[] 64
$e1 = [byte[]](0x80, 0xFE, 0xFF, 0xFF, 0x07, 0xFE, 0xFF, 0xFF); $e1.CopyTo($t, 0)
[BitConverter]::GetBytes([uint32]$REND).CopyTo($t, 8); [BitConverter]::GetBytes([uint32]$dn).CopyTo($t, 12)
# the UEFI door (rfOS's BOOTX64.EFI): entry 2, type 0xEF, a FAT16 volume of
# 65536 sectors at LBA 131072, in rfOS's own space where nothing else lives
# (TempleOS ends near 115808, Leonardo's pack starts at 524288), made by
# tools/road/mkesp.c as esp.img: with no esp.img beside this script, no entry
$espF = Join-Path $here 'esp.img'; $espB = $null
if (Test-Path -LiteralPath $espF) {
    $espB = [IO.File]::ReadAllBytes($espF)
    if ($espB.Length % 512 -or $espB.Length -gt 65536 * 512) { throw 'esp.img is not a whole-sector UEFI volume of at most 32 MB. Nothing written.' }
    $e2 = [byte[]](0x00, 0xFE, 0xFF, 0xFF, 0xEF, 0xFE, 0xFF, 0xFF); $e2.CopyTo($t, 16)
    [BitConverter]::GetBytes([uint32]131072).CopyTo($t, 24); [BitConverter]::GetBytes([uint32]65536).CopyTo($t, 28)
}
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
    # the table goes on last: once Windows sees it, it mounts the drive part
    # and refuses writes there (the clean start first, the image last)
    Put ($REND * 512) (New-Object byte[] 1MB) 'a clean start for the drive'
    Put (81920L * 512) $isoB 'TempleOS V5.03 (LBA 81920)'
    if ($espB) { Put (131072L * 512) $espB 'the UEFI door, EFI\BOOT\BOOTX64.EFI (LBA 131072)' }
    $text = "ISOS on this stick: name, first LBA, bytes`n"
    $at = 4194304L                                  # riders in rfOS's own space, past 2 GB,
    foreach ($e in $pick | Where-Object { $on[$_.Key] -and $_.To -eq 'rider' }) {   # as drop-iso puts them
        $src = Join-Path $here $e.File
        if (-not (Test-Path -LiteralPath $src)) { continue }
        $b = [IO.File]::ReadAllBytes($src)
        $len = $b.Length                             # the stick takes whole sectors only: a rider
        if ($len % 512) { [Array]::Resize([ref]$b, $len + 512 - $len % 512) }   #   is padded with zeros, its list keeps its bytes
        Put ($at * 512) $b "$($e.Key) (a rider at LBA $at, named $($e.Key))"
        $text += "$($e.Key) $at $len`n"
        $at += [long][math]::Ceiling($b.Length / 1MB) * 2048
    }
    $list = New-Object byte[] 4096
    [Text.Encoding]::ASCII.GetBytes($text).CopyTo($list, 0)
    Put (4190208L * 512) $list 'the rider list (LBA 4190208)'
    Put 0 $imgB 'rfOS (the image, with the table)'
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
# what was chosen: file beside this script -> folder on the drive
$missing = @()
foreach ($e in $pick | Where-Object { $on[$_.Key] -and $_.To -ne 'rider' }) {
    $src = Join-Path $here $e.File
    if (Test-Path -LiteralPath $src) { Copy-Item -Recurse -LiteralPath $src -Destination (Join-Path $d $e.To); "  $($e.Key) -> $(Join-Path $d $e.To)" }
    else { $missing += $e.Key }
}
""
if ($missing) {
    "Chosen but not in this folder, so not on the stick: $($missing -join ', ')."
    if ($missing -contains 'exe' -or $missing -contains 'ovcli') { "  (Windows Defender may have quarantined it as Wacatac.B!ml, a false positive on small unsigned programs: Windows Security > Protection history can restore it, then run this again.)" }
}
Write-VolumeCache -DriveLetter $p.DriveLetter               # all of it on the stick now, nothing waiting in
Set-Location -LiteralPath $env:SystemRoot                   #   Windows' cache, and this window off the drive,
[GC]::Collect(); [GC]::WaitForPendingFinalizers()           #   so Windows lets it be ejected
"The stick is ready: $what. It opens in Windows as $d (RFOS)."
"Double-click rfos-self.exe on it: rfOS, F5 the wormhole, F6 an ISO from the ISOs folder, drag files onto the window."
"Or start a computer from it the BIOS (legacy) way."
if ($made) { "Your own key is on the stick, in rfOS's part, and a copy is in $made. Keep it private: whoever holds it is you in the ark. It is not an admin key." }
else { "The key $Key is on the stick, in rfOS's part: whoever holds the stick holds that key." }
