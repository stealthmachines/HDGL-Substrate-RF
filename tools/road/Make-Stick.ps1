# Make-Stick.ps1: makes the rfOS stick, laid out as this version uses it, from
# Windows: the image at the start (rfOS, its modules, the store), TempleOS
# V5.03's released ISO at LBA 81920 (the volume rfOS checks and steps), and
# the rest of the stick free for riders from 2 GB on (rfos-self drop <file>).
# Each part is read back and compared. Everything on the stick is replaced.
#
#   powershell -ExecutionPolicy Bypass -File .\Make-Stick.ps1 -Image <gate9r_full.img> -Iso <TempleOS-V5.03.ISO>
#   -Target <file>: write into a file instead of a stick (for trying it)
#
# Put-Key.ps1 first, on the image, if `wormhole` on this stick should be you,
# the ark's admin. No third-party code. Needs Administrator for a stick.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
param([Parameter(Mandatory)][string]$Image, [Parameter(Mandatory)][string]$Iso, [string]$Target)
$ErrorActionPreference = 'Stop'
$Image = (Resolve-Path -LiteralPath $Image).ProviderPath
$Iso = (Resolve-Path -LiteralPath $Iso).ProviderPath
$imgB = [IO.File]::ReadAllBytes($Image)
$isoB = [IO.File]::ReadAllBytes($Iso)
if ($imgB.Length -ne 81920 * 512) { throw "$Image is $($imgB.Length) bytes; this version's image is $(81920 * 512). Nothing was written." }
if ([Text.Encoding]::ASCII.GetString($isoB, 32769, 5) -ne 'CD001') { throw "$Iso is not an ISO. Nothing was written." }
if ($isoB.Length % 512) { $pad = New-Object byte[] ($isoB.Length + 512 - $isoB.Length % 512); $isoB.CopyTo($pad, 0); $isoB = $pad }

if ($Target) {
    $s = [IO.File]::Open($Target, 'OpenOrCreate', 'ReadWrite')
    if ($s.Length -lt 4194304L * 512) { $s.SetLength(4194304L * 512) }
    $what = $Target
} else {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
        Start-Process powershell -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`"", '-Image', "`"$Image`"", '-Iso', "`"$Iso`"")
        return
    }
    $u = @(Get-Disk | Where-Object BusType -eq USB)
    if (-not $u) { throw 'Put the USB stick in first.' }
    $u | ForEach-Object { "$($_.Number)  $($_.FriendlyName)  $([math]::Round($_.Size / 1e9)) GB" } | Out-Host
    $n = Read-Host 'Everything on it will be gone. Type its number'
    $k = $u | Where-Object { "$($_.Number)" -eq $n }
    if (-not $k) { 'Nothing written.'; return }
    if ($k.Size -lt 4194304L * 512 + 1MB) { throw 'That stick is smaller than 2 GB: too small for riders. Nothing written.' }
    if ($k.PartitionStyle -ne 'RAW') { Clear-Disk -Number $k.Number -RemoveData -RemoveOEM -Confirm:$false }
    $w = Add-Type -PassThru -Name W -MemberDefinition '[DllImport("kernel32",SetLastError=true,CharSet=CharSet.Unicode)]public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string a,uint b,uint c,IntPtr d,uint e,uint f,IntPtr g);'
    $h = $w::CreateFile("\\.\PhysicalDrive$($k.Number)", 3221225472, 3, 0, 3, 0, 0)
    if ($h.IsInvalid) { throw 'Windows would not open the stick.' }
    $s = New-Object IO.FileStream($h, [IO.FileAccess]3, 512)
    $what = "$($k.FriendlyName) (disk $($k.Number))"
}
function Put($at, [byte[]]$b, $name) {
    for ($o = 0; $o -lt $b.Length; $o += 1MB) {
        $m = [math]::Min(1MB, $b.Length - $o)
        [void]$s.Seek($at + $o, 'Begin'); $s.Write($b, $o, $m)
        Write-Progress -Activity "Writing $name" -PercentComplete ([int](100 * ($o + $m) / $b.Length))
    }
    $s.Flush()
    $r = New-Object byte[] $b.Length
    [void]$s.Seek($at, 'Begin'); $got = 0
    while ($got -lt $b.Length) { $k = $s.Read($r, $got, $b.Length - $got); if ($k -le 0) { break }; $got += $k }
    $sha = [Security.Cryptography.SHA256]::Create()
    if ([BitConverter]::ToString($sha.ComputeHash($r)) -ne [BitConverter]::ToString($sha.ComputeHash($b))) { throw "$name does not read back the same. The stick is not ready." }
    "$name written and read back identical"
}
try {
    Put 0 $imgB 'the image (rfOS)'
    Put (81920L * 512) $isoB 'TempleOS V5.03 (LBA 81920)'
    $list = New-Object byte[] 4096
    [Text.Encoding]::ASCII.GetBytes("ISOS on this stick: name, first LBA, bytes`n").CopyTo($list, 0)
    Put (4190208L * 512) $list 'the empty rider list (LBA 4190208)'
} finally { $s.Close() }
""
"The stick is ready: $what."
"Riders from 2 GB on: rfos-self drop <file> (or drag files onto rfos-self.exe)."
"Start a computer from it the BIOS (legacy) way, or run rfos-self.exe with it plugged in."
