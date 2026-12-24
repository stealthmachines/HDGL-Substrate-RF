:; # burn: writes the small rfOS onto a USB stick. Windows: open it. Mac, Linux: sudo sh burn.cmd
:; if [ -d /sys/block ];then L=$(for i in /sys/block/sd*;do case $(readlink -f $i) in */usb*)echo /dev/${i##*/} $(cat $i/device/model) $(($(cat $i/size)/1953125))GB;;esac;done);else L=$(diskutil list external physical|grep ^/dev);fi
:; [ "$L" ]||{ echo "Put a USB stick in first.";exit 1;}
:; echo "$L";printf 'Everything on it will be gone. Type its /dev name: ';read d;echo "$L"|grep -q "^$d " ||exit 1
:; diskutil unmountDisk $d 2>/dev/null||umount $d?* 2>/dev/null
:; tail -n1 "$0"|(base64 -d 2>/dev/null||base64 -D)|gunzip|dd of=$d bs=512 2>/dev/null&&sync&&echo "Done. Start a computer from it, the BIOS (legacy) way."||echo "Could not write it. Try: sudo sh burn.cmd";exit
@echo off
fltmc >nul 2>&1||(powershell -c "start -verb runas '%~f0'"&exit /b)
set F=%~f0
powershell -nop -c "iex(gc -lit $env:F)[-2]"
pause
exit /b
$u=@(Get-Disk|? BusType -eq USB);if(!$u){'Put a USB stick in first.';return};$u|%{"$($_.Number)  $($_.FriendlyName)  $([int]($_.Size/1e9)) GB"}|Out-Host;$n=Read-Host 'Everything on it will be gone. Type its number';$k=$u|?{"$($_.Number)" -eq $n};if(!$k){'Nothing written.';return};$z=New-Object IO.Compression.GZipStream((New-Object IO.MemoryStream(,[Convert]::FromBase64String((gc -lit $env:F)[-1]))),[IO.Compression.CompressionMode]0);$m=New-Object IO.MemoryStream;$z.CopyTo($m);$b=$m.ToArray();if($k.PartitionStyle -ne 'RAW'){Clear-Disk -Number $n -RemoveData -RemoveOEM -Confirm:$false};$w=Add-Type -PassThru -Name W -MemberDefinition '[DllImport("kernel32",SetLastError=true,CharSet=CharSet.Unicode)]public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string a,uint b,uint c,IntPtr d,uint e,uint f,IntPtr g);';$h=$w::CreateFile("\\.\PhysicalDrive$n",3221225472,3,0,3,0,0);if($h.IsInvalid){'Windows would not open the stick.';return};$s=New-Object IO.FileStream($h,[IO.FileAccess]3,512);$s.Write($b,0,$b.Length);$s.Flush();$s.Close();'Done. Start a computer from it, the BIOS (legacy) way.'
