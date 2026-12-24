#!/bin/sh
case $1 in
bound|renew)
    ip addr flush dev "$interface"
    ip addr add "$ip/${mask:-24}" dev "$interface"
    ip route del default 2>/dev/null
    for r in $router; do ip route add default via "$r" dev "$interface"; echo "$r" > /tmp/gw; break; done
    echo "$ip" > /tmp/ip ;;
deconfig) ip addr flush dev "$interface" ;;
esac
