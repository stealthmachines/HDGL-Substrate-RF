# join.sh: the questions. Runs in the Linux face; its words show in rfOS and
# the lines typed there come here.
say() { echo "[wifi] $*"; }
ask() { echo "[wifi] $*"; read -r ans; }
cli() { wpa_cli -p /tmp/wpa -i "$IF" "$@" 2>/dev/null; }

say "the Linux face is up ($(cut -d. -f1 /proc/uptime) s); finding a driver for the adapter"
# the lent device: a network adapter, or a USB controller holding one (then
# the controller's driver, and each device that comes up behind it)
[ -n "$HWSIM" ] || for d in /sys/bus/pci/devices/*; do
    case $(cat "$d/class") in 0x02*|0x0c03*) modprobe -q "$(cat "$d/modalias")" ;; esac
done
usbs() {
    for m in /sys/bus/usb/devices/*/modalias; do
        [ -e "$m" ] || continue
        grep -qxF "$m" /tmp/usbseen 2>/dev/null && continue
        echo "$m" >> /tmp/usbseen
        modprobe -q "$(cat "$m")"
    done
}
IF= WL=
n=0
while [ -z "$IF" ] && [ $n -lt 30 ]; do
    [ -n "$HWSIM" ] || usbs
    for d in /sys/class/net/*; do
        i=${d##*/}
        [ "$i" = lo ] && continue
        [ -n "$HWSIM" ] && [ "$i" = "$APIF" ] && continue
        [ -e "$d/device" ] || [ -e "$d/phy80211" ] || continue
        IF=$i
        [ -e "$d/phy80211" ] && WL=1
    done
    [ -z "$IF" ] && sleep 1
    n=$((n + 1))
done
if [ -z "$IF" ]; then
    say "no driver here took this adapter. What Linux said:"
    dmesg | tail -n 12
    while :; do sleep 60; done
fi
drv=$(readlink /sys/class/net/$IF/device/driver)
say "driver ${drv##*/}"

# an address of its own for this session: nothing names the computer
mac=$(head -c 5 /dev/urandom | hexdump -ve '1/1 ":%02x"')
ip link set dev "$IF" down 2>/dev/null
if ! ip link set dev "$IF" address "02$mac" || [ "$(cat /sys/class/net/$IF/address)" != "02$mac" ]; then
    say "this adapter would not take an address of its own: it would name the computer to the network, so it is not brought up"
    while :; do sleep 60; done
fi
ip link set lo up
ip link set dev "$IF" up

address() {
    say "asking the network for an address"
    udhcpc -i "$IF" -s /udhcpc.sh -n -t 8 -T 3 -C -V "" >/dev/kmsg 2>&1
}
online() {
    say "online: address $(cat /tmp/ip), way out $(cat /tmp/gw 2>/dev/null)"
    say "rfOS has its shell back. Type: wormhole"
    echo @up
}

if [ -z "$WL" ]; then
    while :; do
        address && break
        ask "no address from this cable. Enter tries again"
    done
    online
    while :; do sleep 60; done
fi

printf 'ctrl_interface=/tmp/wpa\nap_scan=1\n' > /tmp/wpa.conf
wpa_supplicant -B -i "$IF" -D nl80211 -c /tmp/wpa.conf -f /tmp/wpa.log >/dev/kmsg 2>&1

look() {
    say "listening for networks"
    cli scan >/dev/null
    n=0
    while [ $n -lt 25 ]; do
        sleep 1
        cli scan_results | tail -n +2 | sort -t "$(printf '\t')" -k3,3nr |
            awk -F '\t' '$5 != "" && !s[$5]++' | head -n 20 > /tmp/nets
        n=$((n + 1))
        [ $n -ge 5 ] && [ -s /tmp/nets ] && break
    done
    awk -F '\t' '{ k = ($4 ~ /EAP/) ? "company login" : ($4 ~ /PSK/) ? "key" : ($4 ~ /SAE/) ? "WPA3 only" : ($4 ~ /WEP/) ? "WEP" : "open";
        printf "  %2d  %s  (%s, %s dBm)\n", NR, $5, k, $3 }' /tmp/nets
    [ -s /tmp/nets ] || say "none heard yet (is the wireless switch or its Fn key off?)"
}

while :; do
    look
    ask "which number? (Enter: listen again; or type a hidden network's name)"
    [ -z "$ans" ] && continue
    case $ans in
    *[!0-9]*) ssid=$ans flags=PSK ;;
    *) ssid=$(sed -n "${ans}p" /tmp/nets | cut -f5)
       flags=$(sed -n "${ans}p" /tmp/nets | cut -f4) ;;
    esac
    [ -z "$ssid" ] && continue
    hidden=1
    case $flags in
    *PSK*) echo @hide
           ask "its key? (a dot for each letter; rfOS keeps no copy of it)"; key=$ans ;;
    *EAP*) say "that one wants a company login; not given yet"; continue ;;
    *SAE*) say "that one is WPA3 only; not given yet"; continue ;;
    *WEP*) say "that one is WEP; not given"; continue ;;
    *) key= ;;
    esac
    if [ -n "$key" ] && { [ ${#key} -lt 8 ] || [ ${#key} -gt 63 ]; }; then
        say "a key has 8 to 63 characters; that was ${#key}"
        continue
    fi
    cli remove_network all >/dev/null
    cli add_network >/dev/null
    cli set_network 0 ssid "$(printf '%b' "$ssid" | hexdump -ve '1/1 "%02x"')" >/dev/null
    cli set_network 0 scan_ssid $hidden >/dev/null
    if [ -n "$key" ]; then
        cli set_network 0 psk "\"$key\"" >/dev/null
        cli set_network 0 ieee80211w 1 >/dev/null
    else
        cli set_network 0 key_mgmt NONE >/dev/null
    fi
    key= ans=
    : > /tmp/wpa.log
    say "joining $ssid"
    cli select_network 0 >/dev/null
    n=0 st=
    while [ $n -lt 60 ]; do
        cli status | grep -q '^wpa_state=COMPLETED' && { st=ok; break; }
        grep -q 'WRONG_KEY\|may be incorrect' /tmp/wpa.log && { st=key; break; }
        sleep 1
        n=$((n + 1))
    done
    case $st in
    ok) ;;
    key) say "the network says the key is wrong"; cli disable_network 0 >/dev/null; continue ;;
    *) say "it didn't answer in a minute. The last words:"; tail -n 4 /tmp/wpa.log; cli disable_network 0 >/dev/null; continue ;;
    esac
    say "joined"
    address || { say "joined, but it gave no address"; continue; }
    online
    break
done
was=1
while :; do
    sleep 10
    now=0
    cli status | grep -q '^wpa_state=COMPLETED' && now=1
    [ $now = $was ] && continue
    was=$now
    if [ $now = 1 ]; then say "back on the network"; else say "the network went away; looking for it"; fi
done
