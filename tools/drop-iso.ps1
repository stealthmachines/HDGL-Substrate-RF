# drop-iso.ps1: the local file drop. Put files onto the rfOS stick, plugged
# into this PC: ISOs, wifi.pack (the `wifi` Linux face), or any file at all.
#
#   Drop files into  Deploy World Computer\isos\  and run drop-iso.cmd
#   (or: powershell -File drop-iso.ps1 [file ...]).
#   An .iso or .pack is named by the first word of its name (alpine-virt.iso:
#   alpine); any other file keeps its whole name (notes.txt).
#   -Take <name>: copy that rider off the stick into isos\taken\ (anything
#   rfOS left there too, such as templeos.save).
#   In rfOS (bare metal or rfos-self): drop lists them, drop <name> shows one.
#
# Each ISO is written whole, as it is, to the stick past 2 GB, read back and
# compared, then given one line in the stick's ISO list: plain text at LBA
# 4190208 (8 sectors), e.g.
#
#   ISOS on this stick: name, first LBA, bytes
#   alpine 4194304 71303168
#   proxmox 4196352 1480032256
#
# On the H81:  moire templeos isos             shows that list
#              moire templeos iso alpine self  boots that one
#
# The stick is found by what is on it (rfOS's TempleOS volume at LBA 81920),
# never by guessing; nothing below 2 GB is touched. Needs Administrator (raw
# disk writes). No third-party code.
param([string[]]$Iso, [string]$Image, [string]$Take)   # -Image: a stick image file instead of the stick

$ErrorActionPreference = 'Stop'
if (-not $Image -and -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
    $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$PSCommandPath`"") + @($Iso | ForEach-Object { "`"$_`"" })
    Start-Process powershell -Verb RunAs -ArgumentList $args2
    return
}
$IX_LBA   = 4190208
$SLOT0    = 4194304
$ALIGN    = 2048                       # each ISO starts on a 1 MB boundary
$here     = Split-Path -Parent $MyInvocation.MyCommand.Path

function Read-Sectors($fs, [long]$lba, [int]$n) {
    $buf = New-Object byte[] ($n * 512)
    $fs.Seek($lba * 512, 'Begin') | Out-Null
    $got = 0
    while ($got -lt $buf.Length) {
        $r = $fs.Read($buf, $got, $buf.Length - $got)
        if ($r -le 0) { throw "read stopped at LBA $lba" }
        $got += $r
    }
    return ,$buf
}

function Find-Stick {
    foreach ($d in Get-CimInstance Win32_DiskDrive) {
        if ($d.InterfaceType -ne 'USB' -and $d.MediaType -notmatch 'Removable') { continue }
        $path = "\\.\PHYSICALDRIVE$($d.Index)"
        try {
            $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
            $pvd = Read-Sectors $fs (81920 + 64) 1
            $fs.Close()
            if ([Text.Encoding]::ASCII.GetString($pvd, 1, 5) -eq 'CD001') {
                return [pscustomobject]@{ Path = $path; Size = [long]$d.Size; Model = $d.Model }
            }
        } catch { }
    }
    return $null
}

if ($Image) { $stick = [pscustomobject]@{ Path = (Resolve-Path $Image).Path; Size = (Get-Item $Image).Length; Model = 'image file' } } else { $stick = Find-Stick }
if (-not $stick) { throw "No rfOS stick found (looked for its TempleOS volume at LBA 81920 on USB disks). Plug it in, run as Administrator." }
Write-Host "rfOS stick: $($stick.Model) $([math]::Round($stick.Size / 1GB, 1)) GB at $($stick.Path)"

if (-not $Iso) {
    # the isos folder: beside this tool's folder, or up to three folders above
    $up = $here; $dir = Join-Path $here 'isos'
    foreach ($k in 1..3) { if (-not (Test-Path $dir)) { $up = Split-Path -Parent $up; if (-not $up) { break }; $dir = Join-Path $up 'isos' } }
    if (-not $Take) {
        $Iso = @(Get-ChildItem -Path $dir -File -ErrorAction SilentlyContinue | ForEach-Object FullName)
        if (-not $Iso) { throw "No files given, and none in $dir" }
    }
}

$fs = New-Object IO.FileStream($stick.Path, 'Open', 'ReadWrite', 'ReadWrite')
try {
    # the list as it is now
    $ix = Read-Sectors $fs $IX_LBA 8
    $text = [Text.Encoding]::ASCII.GetString($ix).Split([char]0)[0]
    $lines = New-Object Collections.Generic.List[string]
    if ($text.StartsWith('ISOS')) {
        foreach ($l in $text.Split("`n")) { if ($l -match '^\S+ \d+ \d+$') { $lines.Add($l) } }
    }
    $next = [long]$SLOT0
    foreach ($l in $lines) {
        $p = $l.Split(' ')
        $end = [long]$p[1] + [math]::Ceiling([double]$p[2] / 512)
        $end = [math]::Ceiling($end / $ALIGN) * $ALIGN
        if ($end -gt $next) { $next = [long]$end }
    }

    if ($Take) {
        $l = @($lines | Where-Object { $_.Split(' ')[0] -eq $Take })
        if (-not $l) { throw "No rider '$Take' on the stick" }
        $p = $l[0].Split(' '); $left = [long]$p[2]
        $tdir = Join-Path (Join-Path (Split-Path -Parent $here) 'isos') 'taken'
        New-Item -ItemType Directory -Force $tdir | Out-Null
        $outf = Join-Path $tdir $Take
        $o = [IO.File]::Create($outf)
        $buf = New-Object byte[] (1MB)
        $fs.Seek([long]$p[1] * 512, 'Begin') | Out-Null
        while ($left -gt 0) {
            $n = [int][math]::Min($buf.Length, [math]::Ceiling($left / 512) * 512)
            $got = 0
            while ($got -lt $n) { $got += $fs.Read($buf, $got, $n - $got) }
            $use = [int][math]::Min($n, $left)
            $o.Write($buf, 0, $use); $left -= $use
        }
        $o.Close()
        Write-Host "$Take ($($p[2]) bytes) -> $outf"
        return
    }

    foreach ($f in $Iso) {
        $item = Get-Item $f
        if ($item.Extension -in '.iso', '.pack') { $name = ($item.BaseName -split '[-_ ]')[0].ToLower() }
        else { $name = ($item.Name -replace '\s', '_').ToLower() }
        $taken = @($lines | ForEach-Object { $_.Split(' ')[0] })
        $base = $name; $k = 2
        while ($taken -contains $name) { $name = "$base$k"; $k++ }
        $bytes = $item.Length
        $sectors = [math]::Ceiling($bytes / 512)
        if (($next + $sectors) * 512 -gt $stick.Size) { throw "$($item.Name) doesn't fit on the stick" }
        if (($next + $sectors) -gt 11657216) { throw "$($item.Name) doesn't fit in the riders' space (it ends at LBA 11657216, 5.6 GB: the face checkpoints follow it, then the drive at 8 GB)" }
        if ((($lines.Count + 2) * 40) -gt 4000) { throw "The ISO list is full" }

        Write-Host "$($item.Name) -> '$name' at LBA $next ($([math]::Round($bytes / 1MB)) MB)"
        $in = [IO.File]::OpenRead($item.FullName)
        $buf = New-Object byte[] (1MB)
        $fs.Seek($next * 512, 'Begin') | Out-Null
        $done = [long]0
        $sha = [Security.Cryptography.SHA256]::Create()
        while (($r = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            if ($r % 512) { [Array]::Clear($buf, $r, 512 - $r % 512); $w = $r + 512 - $r % 512 } else { $w = $r }
            $fs.Write($buf, 0, $w)
            $sha.TransformBlock($buf, 0, $r, $null, 0) | Out-Null
            $done += $r
            Write-Progress -Activity "Writing $($item.Name)" -PercentComplete ([int](100 * $done / $bytes))
        }
        $in.Close(); $fs.Flush()
        $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0) | Out-Null
        $want = [BitConverter]::ToString($sha.Hash)

        # read it back from the stick and compare
        $fs.Seek($next * 512, 'Begin') | Out-Null
        $sha2 = [Security.Cryptography.SHA256]::Create()
        $left = $bytes
        while ($left -gt 0) {
            $n = [int][math]::Min($buf.Length, [math]::Ceiling($left / 512) * 512)
            $got = 0
            while ($got -lt $n) { $got += $fs.Read($buf, $got, $n - $got) }
            $use = [int][math]::Min($n, $left)
            $sha2.TransformBlock($buf, 0, $use, $null, 0) | Out-Null
            $left -= $use
            Write-Progress -Activity "Checking $($item.Name)" -PercentComplete ([int](100 * ($bytes - $left) / $bytes))
        }
        $sha2.TransformFinalBlock((New-Object byte[] 0), 0, 0) | Out-Null
        if ([BitConverter]::ToString($sha2.Hash) -ne $want) { throw "$($item.Name): the stick doesn't read back the same. Not added to the list." }

        $lines.Add("$name $next $bytes")
        $next = [math]::Ceiling(($next + $sectors) / $ALIGN) * $ALIGN
        if ($item.Extension -eq '.iso') { Write-Host "  read back identical; in rfOS: moire templeos iso $name self" }
        else { Write-Host "  read back identical; in rfOS: drop $name" }
    }

    $out = "ISOS on this stick: name, first LBA, bytes`n" + (($lines -join "`n") + "`n")
    $ixb = New-Object byte[] 4096
    $enc = [Text.Encoding]::ASCII.GetBytes($out)
    [Array]::Copy($enc, $ixb, $enc.Length)
    $fs.Seek([long]$IX_LBA * 512, 'Begin') | Out-Null
    $fs.Write($ixb, 0, 4096); $fs.Flush()
    Write-Host ""
    Write-Host $out
} finally { $fs.Close() }
