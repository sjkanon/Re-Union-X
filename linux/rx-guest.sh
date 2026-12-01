#!/system/bin/sh
# [fork sjkanon] Bereidt een Android 9-VM (AVD of Android-x86) voor op de originele 4.3.1-client, als root:
#   sh /data/local/tmp/rx/rx-guest.sh <host-ip>
# Variant van tools/ldplayer/phaseb-guest.sh voor een server zonder root op de Linux-host: de poorten
# 80/443 (van het spel) en 53 (alles behalve root) gaan naar host-ip:8080/8443/15353.
# Opnieuw draaien na elke herstart van de VM: niets hiervan is blijvend.
set -u
IP=${1:?gebruik: rx-guest.sh <host-ip>}
GAME=com.square_enix.android_googleplay.khuxww
C=/system/etc/security/cacerts
SRC=/data/local/tmp/rx
fail() { echo "RX:ERROR $1"; exit 1; }

# 1. CA als systeem-CA (de client negeert gebruikers-CA's): tmpfs-kopie over de systeemmap
if ! grep -q " $C tmpfs" /proc/mounts; then
  rm -rf /data/local/tmp/cacerts && mkdir -p /data/local/tmp/cacerts && cp $C/* /data/local/tmp/cacerts/ \
    || fail 'systeem-CA-map niet te kopiëren'
  mount -t tmpfs tmpfs $C || fail 'tmpfs over de systeem-CA-map lukt niet'
  # mislukt het terugzetten, dan de lege tmpfs weghalen: anders werkt geen enkele TLS-verbinding meer in de VM
  cp /data/local/tmp/cacerts/* $C/ || { umount $C; fail "systeem-CA's niet terug te zetten"; }
fi
ls $SRC/*.0 >/dev/null 2>&1 || fail "geen CA (*.0) in $SRC"
cp $SRC/*.0 $C/ && chown root:root $C/* && chmod 644 $C/*
chcon u:object_r:system_file:s0 $C/* 2>/dev/null
echo "CA: $(ls $SRC/*.0)"

# 2. klok vóór 29-6-2021, anders toont de client «End of Service» en maakt geen verbinding
settings put global auto_time 0; settings put global auto_time_zone 0
date 051512002021.00 >/dev/null && echo "klok: $(date)"

# 3. netwerk
UID_=$(stat -c %u /data/data/$GAME 2>/dev/null) || fail 'het spel is niet geïnstalleerd'
settings put global private_dns_mode off
iptables -t nat -N RX_NAT 2>/dev/null; iptables -t nat -F RX_NAT
iptables -t nat -C OUTPUT -j RX_NAT 2>/dev/null || iptables -t nat -A OUTPUT -j RX_NAT
iptables -t nat -A RX_NAT -p tcp -m owner --uid-owner $UID_ --dport 80 -j DNAT --to-destination $IP:8080
iptables -t nat -A RX_NAT -p tcp -m owner --uid-owner $UID_ --dport 443 -j DNAT --to-destination $IP:8443
for p in udp tcp; do iptables -t nat -A RX_NAT -p $p --dport 53 -m owner ! --uid-owner 0 -j DNAT --to-destination $IP:15353; done
iptables -C OUTPUT -p tcp --dport 853 -j REJECT 2>/dev/null || iptables -I OUTPUT -p tcp --dport 853 -j REJECT
echo "spel (uid $UID_): 80->$IP:8080, 443->$IP:8443; DNS->$IP:15353; DNS-over-TLS dicht"
echo "RX:READY"
