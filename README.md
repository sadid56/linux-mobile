# Linux Mobile

Mobile-first Linux workspace for Android built with Flutter (Material 3) and a Kotlin PRoot runtime. Ships with **Debian + GNOME Mobile** (GTK4 / Libadwaita touch-adaptive apps) as the active environment, with Arch Linux and Ubuntu planned as optional distros.

## Build on PC

1. Install Flutter SDK and Android SDK (API 35).
2. Fetch ARM64 native binaries (`proot`, `libtalloc`, `busybox`):
   ```bash
   chmod +x scripts/fetch_binaries.sh
   ./scripts/fetch_binaries.sh
   ```
   _(Install `patchelf` first so `libproot.so` links directly to `libtalloc.so` inside `jniLibs`.)_
3. If Gradle wrapper (`android/gradlew`) is not generated yet, initialize it once:
   ```bash
   (cd android && gradle wrapper)
   ```
4. Resolve Dart packages and build:
   ```bash
   flutter pub get
   flutter build apk --release --target-platform android-arm64
   ```
5. Install `build/app/outputs/flutter-apk/app-release.apk` along with **Termux:X11** on your Android device.

## First Run on Phone

1. Open **Termux:X11** -> Preferences -> set Display resolution mode to **Scaled**. (Linux Mobile applies the **Direct touch** / **Trackpad** setting from its own touch toggle.)
2. Open **Linux Mobile**. If Termux:X11 is missing, tap **Install Termux:X11** to fetch and install the latest release.
3. Tap **Install Debian + GNOME**.
4. Once ready, tap **Start Session** or launch any GNOME Mobile app directly from the grid.
