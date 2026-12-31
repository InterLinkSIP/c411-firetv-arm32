#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# Local experimental ARMv7 build of the supplied C411 beta-v0.36.0 source.
# Usage: bash build-c411-firetv.sh /path/to/c411-app-beta-v0.36.0.zip [prepare|native|build]
# The original source archive and existing Android/Fire TV installations are untouched.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $# -ge 1 && $# -le 2 ]] || die 'usage: build-c411-firetv.sh SOURCE.zip [prepare|native|build]'
archive="$(realpath "$1")"
phase="${2:-build}"
case "$phase" in prepare|native|build) ;; *) die "unknown phase: $phase";; esac
[[ -f "$archive" ]] || die "source archive not found: $archive"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ "$(sha256sum "$archive" | cut -d' ' -f1)" == "$expected" ]] || die 'source archive differs from the verified beta-v0.36.0 file'
[[ "$(uname -s)" == Linux ]] || die 'run this script on Linux, not Windows'
[[ "$(uname -m)" == x86_64 ]] || die 'the pinned Android toolchain is Linux x86_64'
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
mkdir -p "$work"
if [[ ! -f "$work/source-ready.sha256" ]]; then
  [[ ! -e "$work/source" ]] || die "source directory exists without a completion marker: $work/source"
  mkdir "$work/source"
  unzip -q "$archive" -d "$work/source"
  [[ -f "$src/.fvmrc" && -f "$src/android/app/build.gradle.kts" ]] || die 'unexpected archive layout'
  printf '%s\n' "$expected" > "$work/source-ready.sha256"
fi
[[ "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'existing build workspace belongs to a different source archive'
cd "$src"
# Patch exactly the currently unsupported ABI; leave signing, crypto and link gates intact.
python3 - <<'PY'
from pathlib import Path
changes = [
    ('android/app/build.gradle.kts', '"android-arm" to AndroidAbi("armeabi-v7a", libraryDoor = false)', '"android-arm" to AndroidAbi("armeabi-v7a", libraryDoor = true)'),
    ('tool/build_crypto_android.sh', 'KNOWN_ABIS=(arm64-v8a x86_64)', 'KNOWN_ABIS=(armeabi-v7a arm64-v8a x86_64)'),
    ('tool/build_link_android.sh', 'KNOWN_ABIS=(arm64-v8a x86_64)', 'KNOWN_ABIS=(armeabi-v7a arm64-v8a x86_64)'),
]
for name, old, new in changes:
    p = Path(name)
    data = p.read_text()
    if data.count(old) == 1 and new not in data:
        p.write_text(data.replace(old, new))
        print("Patched:", name)
    elif data.count(new) == 1 and old not in data:
        print("Already patched:", name)
    else:
        raise SystemExit("Unexpected source content: " + name)
PY
find tool native/c411d/engine-fork -type f -name '*.sh' -exec chmod u+x {} +
if [[ -f android/gradlew ]]; then chmod u+x android/gradlew; fi
echo "Source prepared: $src"
if [[ "$phase" == prepare ]]; then exit 0; fi
# Use dedicated toolchain/cache locations, not the user's other projects.
for tool in git curl unzip zip python3 make gcc g++ cmake ninja pkg-config clang; do
  command -v "$tool" >/dev/null || die "missing prerequisite: $tool"
done
export CARGO_HOME="$work/cargo"
export RUSTUP_HOME="$work/rustup"
export PUB_CACHE="$work/pub-cache"
export GRADLE_USER_HOME="$work/gradle"
export RUNNER_TEMP="$work/flutter-work"
mkdir -p "$RUNNER_TEMP"
# Fetch the Android SDK, NDK and JDK using the source project's exact checksum pins.
bash tool/ci/android_toolchain.sh "$work/android-toolchain"
export JAVA_HOME="$work/android-toolchain/jdk"
export ANDROID_HOME="$work/android-toolchain/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
export PATH="$CARGO_HOME/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
# Rust, cargo-ndk and the ARM32 target.
bash tool/rustup_bootstrap.sh
bash tool/rustup_locked.sh toolchain install
bash tool/rustup_locked.sh target add armv7-linux-androideabi
if [[ "$(cargo ndk --version 2>/dev/null || true)" != 'cargo-ndk 4.1.2' ]]; then
  cargo install cargo-ndk --locked --version 4.1.2
fi
# Keep the project's 16 KiB ELF alignment verification enabled even on ARM32.
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS='-C link-arg=-Wl,-z,max-page-size=16384'
echo 'Building the native crypto library for ARM32...'
bash tool/build_crypto_android.sh --abi armeabi-v7a
echo 'Building the native link library for ARM32...'
bash tool/build_link_android.sh --abi armeabi-v7a
echo 'Both native libraries were built and checked by the upstream scripts.'
if [[ "$phase" == native ]]; then exit 0; fi
# Bootstrap the exact Flutter SDK pinned by the source archive.
flutter_bin="$(bash tool/ci/flutter_pinned.sh)"
export PATH="$flutter_bin:$PATH"
flutter --version
flutter precache --android
flutter pub get --enforce-lockfile
flutter build apk --release --target-platform android-arm --dart-define=C411_CHANNEL=beta --dart-define=C411_BASE_URL=https://c411.org --dart-define=C411_ZIKER_ORIGIN=https://ziker.c411.org
apk="$src/build/app/outputs/flutter-apk/app-release.apk"
[[ -f "$apk" ]] || die "release APK not found at $apk"
# Require only ARM32 native libraries and all four core shared objects.
python3 - "$apk" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    names = {n for n in z.namelist() if n.startswith('lib/') and n.endswith('.so')}
    abis = {n.split('/')[1] for n in names}
    if abis != {'armeabi-v7a'}:
        raise SystemExit(f'Unexpected APK ABIs: {abis}')
    for lib in ('libapp.so', 'libflutter.so', 'libc411_crypto.so', 'libc411_link_ffi.so'):
        name = f'lib/armeabi-v7a/{lib}'
        if name not in names:
            raise SystemExit(f'Missing library: {name}')
    for name in sorted(names):
        with z.open(name) as f:
            header = f.read(20)
        if header[:5] != b'\x7fELF\x01' or header[5] != 1 or int.from_bytes(header[18:20], 'little') != 40:
            raise SystemExit(f'Not 32-bit ARM ELF: {name}')
    print(f'Verified {len(names)} ARM32 native libraries.')
PY
# Sign with a local key, not the C411 publisher's key. Keep it private.
umask 077
key="$work/firetv-local.keystore"
if [[ ! -f "$key" ]]; then
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$key" -alias firetv-local -keyalg RSA -keysize 3072 -validity 3650 -dname 'CN=C411 local Fire TV test'
fi
out="$work/c411-beta-v0.36.0-firetv-armeabi-v7a.apk"
aligned="$work/c411-firetv-aligned-unsigned.apk"
zipalign -P 16 -f 4 "$apk" "$aligned"
apksigner sign --ks "$key" --ks-key-alias firetv-local --out "$out" "$aligned"
apksigner verify --verbose "$out"
sha256sum "$out"
printf '\nLocal signed APK: %s\n' "$out"