#!/usr/bin/env bash
# [fork sjkanon] Re-Union X server op Linux, uit een uitgepakt speelpakket (de Windows "Play"-map van het team).
#
#   linux/rx-server.sh <pakketmap> [guest-ip] [bind-ip]
#
#   pakketmap  de map met Play.bat en data/ (of direct de data/-map)
#   guest-ip   het adres van deze pc zoals de Android-VM het ziet (standaard 10.0.2.2 = Android-emulator/AVD;
#              libvirt/virt-manager NAT: 192.168.122.1)
#   bind-ip    waarop de server luistert (standaard 127.0.0.1 voor de AVD; bij libvirt het guest-ip)
#
# Draait zonder root: de server luistert op hoge poorten (HTTP 8080, HTTPS 8443, DNS 15353). In de Android-VM stuurt
# rx-guest.sh 80/443/53 daarheen door, dus de client merkt er niets van.
# Save en logs: ~/.local/share/re-union-x (overschrijfbaar met RX_DATA). Het pakket zelf blijft ongewijzigd, op
# server/certs na: daar komt een eigen CA voor guest-ip (het origineel gaat één keer naar server/certs.pakket/).
set -euo pipefail

PKG=${1:?gebruik: $0 <pakketmap> [guest-ip] [bind-ip]}
GUEST_IP=${2:-10.0.2.2}
BIND_IP=${3:-127.0.0.1}
DATA=${RX_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/re-union-x}

[ -d "$PKG/data" ] && PKG="$PKG/data"
PKG=$(cd "$PKG" && pwd) || { echo "Map niet gevonden: $1" >&2; exit 1; }
for f in server/server.js package.env start-save.json resources; do
  [ -e "$PKG/$f" ] || { echo "Geen speelpakket: $PKG/$f ontbreekt." >&2; exit 1; }
done
command -v node >/dev/null || { echo "Node.js ontbreekt: sudo pacman -S nodejs" >&2; exit 1; }
command -v openssl >/dev/null || { echo "openssl ontbreekt: sudo pacman -S openssl" >&2; exit 1; }

case $GUEST_IP in ''|*[!0-9.]*) echo "guest-ip moet een IPv4-adres zijn: $GUEST_IP" >&2; exit 1 ;; esac
mkdir -p "$DATA/save" "$DATA/logs" "$DATA/certs"
DATA=$(cd "$DATA" && pwd)
chmod 700 "$DATA/certs"   # ca.key: de VM vertrouwt deze CA als systeem-CA

# Eigen CA + servercertificaat voor guest-ip (geldig vanaf 2020, de client staat op 2021).
SAN=$(openssl x509 -in "$DATA/certs/server.crt" -noout -ext subjectAltName 2>/dev/null || true)
if [ ! -f "$DATA/certs/ca.crt" ] || [ ! -f "$DATA/certs/server.key" ] \
   || ! printf '%s\n' "$SAN" | tr ',' '\n' | sed 's/^ *//' | grep -qxF "IP Address:$GUEST_IP"; then
  echo "== certificaat voor $GUEST_IP maken"
  KHUX_CERT_DIR="$DATA/certs" bash "$PKG/server/make-cert.sh" "$GUEST_IP" >"$DATA/logs/make-cert.log" 2>&1 \
    || { echo "make-cert mislukt, zie $DATA/logs/make-cert.log" >&2; exit 1; }
fi
# Android zoekt systeem-CA's op de oude subject-hash.
HASH=$(openssl x509 -subject_hash_old -noout -in "$DATA/certs/ca.crt")
cp "$DATA/certs/ca.crt" "$DATA/certs/$HASH.0"

# server.js leest altijd server/certs naast zichzelf: origineel één keer bewaren, dan de eigen zetten.
CD="$PKG/server/certs"
if [ -d "$CD" ] && [ ! -d "$PKG/server/certs.pakket" ]; then cp -a "$CD" "$PKG/server/certs.pakket"; fi
mkdir -p "$CD"
for f in ca.crt server.crt server.key; do cp "$DATA/certs/$f" "$CD/$f"; done

[ -f "$DATA/save/player.json" ] || cp "$PKG/start-save.json" "$DATA/save/player.json"
[ -f "$DATA/logs/server.log" ] && mv -f "$DATA/logs/server.log" "$DATA/logs/server.prev.log"

set -a; . "$PKG/package.env"; set +a
export KHUX_PUBLIC_URL="https://$GUEST_IP" KHUX_BIND_HOST="$BIND_IP"
export KHUX_HTTP_PORT=8080 KHUX_HTTPS_PORT=8443 KHUX_DNS_PORT=15353
export KHUX_SAVE="$DATA/save/player.json" KHUX_LOG_DIR="$DATA/logs" KHUX_RESOURCE_DIR="$PKG/resources"
export KHUX_REAL_NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)" KHUX_PYTHON=/nonexistent

cat <<EOF
== Re-Union X server
   pakket   : $PKG
   save     : $DATA/save/player.json
   luistert : $BIND_IP  (HTTP 8080, HTTPS 8443, DNS 15353)
   client   : https://$GUEST_IP
   CA       : $DATA/certs/$HASH.0   (rx-android.sh prep zet hem in de VM)
   log      : $DATA/logs/server.log
Stoppen met Ctrl+C.
EOF
cd "$PKG"
node server/server.js 2>&1 | tee "$DATA/logs/server.log"
