# Projectlog (fork sjkanon/Re-Union-X)

Eigen werk in deze fork; upstream is Re-Union-X/Re-Union-X. Nieuwste bovenaan.

## 2026-12-01: Linux-route verkend

- Fork gemaakt, toevoegingen alleen in `linux/` (README, `rx-server.sh`, `rx-android.sh`, `rx-guest.sh`).
- Server draait op CachyOS zonder root (8080/8443/15353, alleen 127.0.0.1); getest met nagebootst pakket.
- Client: Android 9 + root + klok 2021 + ARM-vertaling nodig. Waydroid/redroid vallen af (delen de hostklok).
  Route A: AVD `google_apis;x86` API 28 (armeabi-v7a via libndk_translation). Route B: Android-x86 9.0-r2 + houdini
  (arm64). Beide nog niet met het echte APK getest: daarvoor is het speelpakket van het team nodig.
