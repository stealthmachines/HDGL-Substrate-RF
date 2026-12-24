# hwsim.sh (tests only, "hwsim" on the command line): two radios of air made in
# the kernel; the second is a WPA2 network to join, "test air", key "correct horse"
modprobe mac80211_hwsim radios=2
export APIF=wlan1
printf 'interface=wlan1\ndriver=nl80211\nssid=test air\nhw_mode=g\nchannel=6\nwpa=2\nwpa_key_mgmt=WPA-PSK\nrsn_pairwise=CCMP\nwpa_passphrase=correct horse\n' > /tmp/ap.conf
hostapd -B /tmp/ap.conf >/dev/kmsg 2>&1
ip addr add 10.9.0.1/24 dev wlan1
printf 'start 10.9.0.20\nend 10.9.0.30\ninterface wlan1\nlease_file /tmp/leases\noption subnet 255.255.255.0\noption router 10.9.0.1\n' > /tmp/dhcpd.conf
: > /tmp/leases
udhcpd /tmp/dhcpd.conf
