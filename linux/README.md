# Re-Union X op Linux (CachyOS/Arch)

> **[fork sjkanon]** Toevoeging in deze fork, niet van het Re-Union X-team. Alles staat in `linux/`, zodat
> `git merge upstream/main` schoon blijft. Officieel ondersteunt het team alleen Windows + LDPlayer 9.5.37.
>
> **Alleen spelen?** Volg het korte [STAPPENPLAN.md](STAPPENPLAN.md).

## Wat je nodig hebt

- **Het speelpakket van het team** (de map met `Play.bat` en `data/`, via hun Discord). De repo heeft alleen de
  servercode. De gegenereerde tabellen, ~4 GB resources, het originele APK 4.3.1, de resourcesleutel en de startsave
  zitten alleen in dat pakket. Het pakket is persoonlijk: niet delen, niet in git zetten.
- `nodejs`, `openssl`, `android-tools` (adb), `jre-openjdk-headless` (voor de SDK-installatie), KVM
  (`/dev/kvm`, gebruiker in groep `kvm`).

## Waarom niet gewoon Waydroid of redroid

De client heeft drie harde eisen (zie `docs/notes/protector.md`):

1. **Android 9 met root.** Op Android 12+ weigert de LIAPP-protector het APK (code 13380225). Een gepatcht APK
   wordt ook geweigerd (code 90).
2. **Een klok vóór 29-6-2021.** Anders toont de client «End of Service» en maakt geen verbinding.
3. **ARM-vertaling.** De bench draait de **arm64**-lib (`lib/arm64-v8a/libcocos2dcpp.so`) via houdini.

Waydroid (Android 11/13) en redroid zijn containers en delen de **systeemklok met de host**. De klok terugzetten
zou je pc op 2021 zetten. Daarom is er een **echte VM** met een eigen klok nodig.

## Opzet

```
 Linux-host                                  Android 9-VM (KVM)
 linux/rx-server.sh                          linux/rx-guest.sh (via rx-android.sh prep)
   node server.js  127.0.0.1:8080  <------   spel-uid tcp/80   (iptables DNAT)
                   127.0.0.1:8443  <------   spel-uid tcp/443
                   127.0.0.1:15353 <------   dns/53 (alles behalve root)
   eigen CA (~/.local/share/re-union-x)  ->  systeem-CA (tmpfs), klok 15-5-2021
```

De server draait **zonder root** op hoge poorten en luistert standaard alleen op 127.0.0.1. Hij is dus niet vanaf
het netwerk bereikbaar. De AVD ziet de host als `10.0.2.2`.

## Stap 1: welke route? Kijk naar het APK

```bash
linux/rx-android.sh abi ~/Games/Re-Union-X     # pad naar het uitgepakte pakket
```

- **armeabi-v7a aanwezig** → route A (AVD). Dit is de makkelijkste route. Het officiële Android 9-image
  `google_apis;x86` r12 heeft `libndk_translation` voor 32-bit ARM (nagekeken op 2026-12-01).
- **alleen arm64-v8a** → route B (Android-x86). Google's Android 9-images vertalen geen arm64 (x86_64 r11: geen
  native bridge).

## Route A: Android-emulator (AVD)

```bash
linux/rx-android.sh avd-install               # eenmalig: SDK + Android 9-image (~1 GB) in ~/.local/share/re-union-x
linux/rx-server.sh ~/Games/Re-Union-X         # terminal 1: server (laat open staan)
linux/rx-android.sh avd-start                 # terminal 2: emulator
linux/rx-android.sh apk ~/Games/Re-Union-X    # eenmalig: originele APK installeren
linux/rx-android.sh play                      # CA, klok, netwerk + spel openen (na elke emulator-start)
```

Eerste keer: tik **KHUX START** en daarna **Download** (~4 GB, van je eigen server).

## Route B: Android-x86 9.0-r2 in virt-manager

1. Maak een VM van `android-x86_64-9.0-r2.iso` (SourceForge, project android-x86, *Release 9.0*): 4 GB RAM,
   ≥ 24 GB schijf, virtio-gpu met 3D (virgl), NAT-netwerk `default`. Installeer met een **schrijfbare** `/system`.
2. Houdini voor Android 9 (arm64): de officiële download (`dl.android-x86.org/houdini/9_z`) is offline. Dezelfde
   bestanden staan in `rote66/vendor_intel_proprietary_houdini` op commit `46682f42`. Dat is de commit die
   redroid-script voor 9.0.0 gebruikt. Zet ze in `/system` en schakel *Settings → Android-x86 options → Native
   bridge* in. **Nog niet getest.**
3. Server op het libvirt-bridge-adres, zodat de VM hem bereikt:
   ```bash
   linux/rx-server.sh ~/Games/Re-Union-X 192.168.122.1 192.168.122.1
   ```
   Staat er een firewall aan (ufw/firewalld), sta dan tcp 8080/8443 en udp/tcp 15353 toe op `virbr0`.
4. In de VM: *Developer options → ADB over network*. Daarna op de host:
   ```bash
   adb connect <vm-ip>:5555
   linux/rx-android.sh apk ~/Games/Re-Union-X
   linux/rx-android.sh play 192.168.122.1
   ```

## Wat getest is

| Onderdeel | Status |
|---|---|
| Server op CachyOS (Node 26), zonder root, 8080/8443/15353 | ✅ HTTP 200, HTTPS 200 met eigen CA en SNI `psg.sqex-bridge.jp`, DNS-hijack → `10.0.2.2` |
| `rx-server.sh` met nagebootst pakket (certs, save, logs) | ✅ |
| Android 9 `google_apis;x86` r12 heeft ARM-vertaling (armeabi-v7a) | ✅ image-inhoud nagekeken |
| AVD/Android-x86 + echt APK + LIAPP | ⬜ nog niet: daarvoor zijn het pakket en het APK nodig |

## Problemen

- **DNS start niet (EADDRINUSE)**: een ander programma gebruikt 15353. Zoek het met `ss -ulpn | grep 15353`.
  Gebruik nooit 5353, want daar zit mDNS/avahi.
- **«End of Service»**: `rx-android.sh play` is niet gedraaid na de laatste start van de VM.
- **Foutcode 13380225/90**: de protector weigert dit apparaat of APK. Meld welk image je gebruikte.
- Logs: `~/.local/share/re-union-x/logs/` (`server.log`, `server.prev.log`, `requests.ndjson`).
