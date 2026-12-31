# Android development build

Build a locally signed APK of **The Syncro Experience 1.34** from the game files in this repository. The builder packages the game with a precompiled Android launcher and Godot runtime. The launcher includes a custom Android GLB picker. Supply your own original 1.34 APK for this Android-only step. The Godot project and tests run without the APK.

## Build from the repository root

Use Godot 4.5.1, Python 3.10 or newer with its standard library, a JDK with `java` and `keytool` on the path, and Android SDK Build Tools 35 with `aapt2`, `zipalign` and `apksigner`. The packaging step was tested on Linux with JDK 21.

Set `SYNCROXP_APK` to your unmodified 1.34 APK outside the repository. Its SHA-256 must be `f1df78d00255fb45f1003c6198ea9719765a1898373907bc1882cbdd71f191b0`. With the tools on your path, run these commands in a POSIX shell.

```sh
export SYNCROXP_APK="/path/to/The-Syncro-Experience-1.34.apk"
python3 tools/stage.py
python3 android/build.py build/assets build/syncroxp.apk
```

Otherwise, set `GODOT` to the Godot executable and `ANDROID_BUILD_TOOLS` to the SDK directory containing the three build tools. For example, in a POSIX shell use the paths for your installation.

```sh
export GODOT="/opt/godot/godot"
export ANDROID_BUILD_TOOLS="$ANDROID_HOME/build-tools/35.0.0"
```

After editing the game, rerun both build commands. The first prepares the game directory, including `project.binary`. The second accepts a staged directory and a destination APK outside that directory. It replaces the output only after verification.

## Signing and installation

The first build creates a private development keystore and password in `android/.local-signing/`. Further builds reuse the pair. Set `SYNCROXP_SIGNING_DIR` to choose another private directory **before the first build**. Keep both files together and out of version control.

The package ID is `uk.syncro.simulator.vanpair`, with version name `1.34.0` and version code `37`. It targets API 35 and requires API 24 or later on an **arm64-v8a** device.

With a test device connected and authorised, install via Android SDK Platform Tools.

```sh
adb install -r build/syncroxp.apk
```

Android requires matching signing certificates for updates. A fresh development key cannot update the original APK in place. Use a separate test device without the original package. Uninstalling the existing game can erase its garage, records and simulator history.

## What is in the runtime

The builder reads your local APK to obtain the original Android manifest, resource table, launcher graphics, DEX files including the GLB picker, native ARM64 libraries, startup arguments and Android baseline profiles. The builder skips the previous game data and signing metadata when writing the new package. It never copies the original signing block. The template fixes the Android package, version, ABI and launcher branding. Changing those requires a corresponding Android runtime build and updated validation in [build.py](build.py). See the [engine licence](../game/licenses/Godot.txt) and [third-party notices](../game/licenses/ThirdParty.txt).

The packager writes each staged game file under `assets/` and generates a new Godot 4.5.1 sparse PCK index containing relative UTF-8 names, sizes and checksums. The runtime supplies `_cl_` and `dexopt/`. The builder ignores those entries and any old `assets.sparsepck` in the stage. It then aligns the APK, signs with Android v2 and v3 schemes and checks the signatures, alignment, package identity, runtime contents and game resources. A successful build validates the package. Run the game on a device to test touch input, graphics, audio and performance.
