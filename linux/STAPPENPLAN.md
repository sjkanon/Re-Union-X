# Stappenplan: Re-Union X op CachyOS

> **[fork sjkanon]** Kort stappenplan. De volledige uitleg staat in [README.md](README.md).

Re-Union X draait niet op Waydroid: het spel moet op Android 9 draaien, met de klok in mei 2021. Daarom draait de
server direct op je pc en het spel in een Android 9-emulator met een eigen klok.

## Vooraf

1. Haal het **speelpakket** op bij het Re-Union X-team (hun Discord). Pak het uit, bijvoorbeeld naar
   `~/Games/Re-Union-X`. Het pakket is persoonlijk: niet delen.
2. Installeer wat nodig is en zet jezelf in de groep `kvm` (daarna opnieuw inloggen):

   ```
   sudo pacman -S nodejs openssl android-tools jre-openjdk-headless
   sudo usermod -aG kvm $USER
   ```

3. Haal de scripts op:

   ```
   git clone -b devel https://github.com/sjkanon/Re-Union-X ~/Re-Union-X
   cd ~/Re-Union-X
   ```

## Stap 1: welke route?

```
linux/rx-android.sh abi ~/Games/Re-Union-X
```

- Zie je **armeabi-v7a**? Ga door met stap 2 (emulator).
- Alleen **arm64-v8a**? Stop hier en meld het: dan wordt het de Android-x86-VM (route B in de [README](README.md)).

## Stap 2: emulator installeren (eenmalig)

```
linux/rx-android.sh avd-install
```

Dit downloadt ongeveer 1 GB. Lees de licenties en accepteer ze met `y`.

## Stap 3: spelen

1. **Terminal 1**: start de server en laat hem open staan:

   ```
   linux/rx-server.sh ~/Games/Re-Union-X
   ```

2. **Terminal 2**: start de emulator, installeer het spel (alleen de eerste keer) en open het:

   ```
   linux/rx-android.sh avd-start
   linux/rx-android.sh apk ~/Games/Re-Union-X
   linux/rx-android.sh play
   ```

3. De eerste keer: tik **KHUX START** en daarna **Download** (ongeveer 4 GB). Houd het spel open tot de download
   klaar is.

De volgende keren: server starten, `avd-start`, `play`. **Altijd `play` na elke start van de emulator**, anders
krijg je «End of Service».

## Als het misgaat

- **«End of Service»**: draai `linux/rx-android.sh play` opnieuw.
- **Foutcode 13380225 of 90**: het spel weigert de emulator. Meld de code.
- **Emulator start niet**: kijk of je in de groep `kvm` zit (`groups`) en lees
  `~/.local/share/re-union-x/emulator.log`.
- **Logs voor een bugmelding**: `~/.local/share/re-union-x/logs/`. Hier staat ook je save (`save/player.json`).
