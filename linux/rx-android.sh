#!/usr/bin/env bash
# [fork sjkanon] Android 9-kant van Re-Union X op Linux. Zie linux/README.md.
#
#   linux/rx-android.sh abi <pakketmap>        welke ARM-libs het APK heeft (bepaalt AVD of Android-x86)
#   linux/rx-android.sh avd-install            Android SDK + Android 9-emulator (x86 met ARM-vertaling) in ~/.local/share
#   linux/rx-android.sh avd-start              start de emulator (eigen venster, eigen klok)
#   linux/rx-android.sh apk <pakketmap>        installeert het originele APK uit het pakket
#   linux/rx-android.sh prep [host-ip]         CA, klok en netwerk in de VM (na elke herstart); host-ip standaard 10.0.2.2
#   linux/rx-android.sh play [host-ip]         prep + spel openen
#
# Werkt via adb op elk geroot Android 9-apparaat: de AVD, een Android-x86-VM (eerst `adb connect <vm-ip>`) of een
# telefoon. Meerdere apparaten? Zet ANDROID_SERIAL.
set -euo pipefail

DATA=${RX_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/re-union-x}
SDK=${ANDROID_SDK_ROOT:-$DATA/sdk}
AVD=rx-android9
IMG='system-images;android-28;google_apis;x86'   # r12: bevat libndk_translation (armeabi-v7a), geen arm64
GAME=com.square_enix.android_googleplay.khuxww
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ANDROID_SDK_ROOT=$SDK ANDROID_AVD_HOME=$DATA/avd
export PATH="$SDK/platform-tools:$SDK/emulator:$SDK/cmdline-tools/latest/bin:$PATH"

die() { echo "$*" >&2; exit 1; }
pkgdir() { local p=${1:?pakketmap ontbreekt}; [ -d "$p/data" ] && p="$p/data"; [ -f "$p/game/khux-4.3.1.apk" ] || die "Geen APK in $p/game"; echo "$p"; }
need_adb() { command -v adb >/dev/null || die "adb ontbreekt: sudo pacman -S android-tools (of eerst: $0 avd-install)"; }
su_sh() { if [ "$(adb shell id -u | tr -d '\r')" = 0 ]; then adb shell "$1"; else adb shell su -c "\"$1\""; fi; }

case "${1:-}" in
abi)
  APK="$(pkgdir "${2:-}")/game/khux-4.3.1.apk"
  ABIS=$(python3 -I -c 'import sys,zipfile; print(" ".join(sorted({n.split("/")[1] for n in zipfile.ZipFile(sys.argv[1]).namelist() if n.startswith("lib/") and n.count("/")>=2})))' "$APK")
  echo "native libs in het APK: ${ABIS:-geen}"
  case " $ABIS " in
    *" armeabi-v7a "*) echo "=> armeabi-v7a aanwezig: de AVD-route (avd-install) kan werken." ;;
    *) echo "=> alleen arm64: de AVD vertaalt dat niet op Android 9; gebruik de Android-x86-route (README)." ;;
  esac ;;
avd-install)
  command -v java >/dev/null || die "Java ontbreekt (sdkmanager): sudo pacman -S jre-openjdk-headless"
  if [ ! -x "$SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
    T=$(mktemp -d)
    curl -fsSL -o "$T/repo.xml" https://dl.google.com/android/repository/repository2-3.xml
    ZIP=$(grep -o 'commandlinetools-linux-[0-9]*_latest\.zip' "$T/repo.xml" | sort -V | tail -1)
    [ -n "$ZIP" ] || die "kon de cmdline-tools niet vinden"
    # sha1 staat in dezelfde repository-xml, vlak voor de url
    SHA=$(grep -B3 "<url>$ZIP</url>" "$T/repo.xml" | sed -n 's/.*<checksum[^>]*>\([0-9a-f]*\)<.*/\1/p' | tail -1)
    curl -f# -o "$T/ct.zip" "https://dl.google.com/android/repository/$ZIP"
    [ -n "$SHA" ] && echo "$SHA  $T/ct.zip" | sha1sum -c --quiet - || die "checksum van $ZIP klopt niet"
    mkdir -p "$SDK/cmdline-tools"; rm -rf "$SDK/cmdline-tools/latest"
    (cd "$T" && unzip -q ct.zip && mv cmdline-tools "$SDK/cmdline-tools/latest"); rm -rf "$T"
  fi
  echo "De Android SDK-licenties volgen; lees en accepteer ze (y)."
  sdkmanager --licenses
  sdkmanager "platform-tools" "emulator" "$IMG"
  mkdir -p "$ANDROID_AVD_HOME"
  echo no | avdmanager create avd -f -n "$AVD" -k "$IMG" -d pixel
  CFG="$ANDROID_AVD_HOME/$AVD.avd/config.ini"
  # liggend 1280x720 zoals de LDPlayer-bench, ruimte voor ~4,3 GB speldata, 4 GB RAM
  sed -i '/^\(hw.lcd.width\|hw.lcd.height\|hw.lcd.density\|hw.ramSize\|disk.dataPartition.size\|hw.keyboard\|hw.gpu.enabled\|hw.gpu.mode\)=/d' "$CFG"
  printf '%s\n' hw.lcd.width=1280 hw.lcd.height=720 hw.lcd.density=240 hw.ramSize=4096 \
    disk.dataPartition.size=16G hw.keyboard=yes hw.gpu.enabled=yes hw.gpu.mode=host >>"$CFG"
  [ -r /dev/kvm ] || echo "LET OP: /dev/kvm niet leesbaar; zet je gebruiker in groep kvm: sudo usermod -aG kvm \$USER (opnieuw inloggen)"
  echo "AVD $AVD klaar. Volgende: $0 avd-start" ;;
avd-start)
  command -v emulator >/dev/null || die "Eerst: $0 avd-install"
  # geen snapshot: elke start koud, zodat de klok/iptables-stappen van prep altijd opnieuw lopen
  nohup emulator -avd "$AVD" -no-snapshot -no-boot-anim -netdelay none -netspeed full >"$DATA/emulator.log" 2>&1 &
  EPID=$!; i=0
  until [ "$(timeout 5 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
    kill -0 $EPID 2>/dev/null || die "De emulator stopte, zie $DATA/emulator.log"
    [ $i -ge 150 ] && die "De emulator startte niet binnen 5 minuten, zie $DATA/emulator.log"
    sleep 2; i=$((i+1))
  done
  adb root >/dev/null; adb wait-for-device
  echo "Emulator gestart (log: $DATA/emulator.log)." ;;
apk)
  need_adb
  APK="$(pkgdir "${2:-}")/game/khux-4.3.1.apk"
  adb install -r "$APK" ;;
prep|play)
  need_adb
  IP=${2:-10.0.2.2}
  case $IP in *[!0-9.]*) die "host-ip moet een IPv4-adres zijn: $IP" ;; esac
  ls "$DATA"/certs/*.0 >/dev/null 2>&1 || die "Nog geen CA: start eerst linux/rx-server.sh (die maakt hem)."
  adb root >/dev/null 2>&1 || true; adb wait-for-device
  adb shell mkdir -p /data/local/tmp/rx
  adb shell 'rm -f /data/local/tmp/rx/*.0'
  adb push "$DATA"/certs/*.0 "$HERE/rx-guest.sh" /data/local/tmp/rx/ >/dev/null
  su_sh "sh /data/local/tmp/rx/rx-guest.sh $IP"
  if [ "$1" = play ]; then
    adb shell am force-stop "$GAME"
    adb shell monkey -p "$GAME" -c android.intent.category.LAUNCHER 1 >/dev/null
    echo "Spel geopend. Eerste keer: KHUX START, dan Download (~4 GB)."
  fi ;;
*)
  sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
