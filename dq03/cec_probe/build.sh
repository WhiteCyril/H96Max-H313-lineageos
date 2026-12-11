#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sdk_dir="${DQ03_CEC_SDK_DIR:-$HOME/DQ03/android-sdk-30}"
out_dir="${DQ03_CEC_OUT_DIR:-$HOME/DQ03/cec-probe-build}"
mkdir -p "$sdk_dir" "$out_dir/classes" "$out_dir/dex"

platform_zip="$sdk_dir/platform-30_r03.zip"
tools_zip="$sdk_dir/build-tools_r35_linux.zip"
if [[ ! -f "$platform_zip" ]]; then
  curl -fL --retry 3 -o "$platform_zip" \
    https://dl.google.com/android/repository/platform-30_r03.zip
fi
if [[ ! -f "$tools_zip" ]]; then
  curl -fL --retry 3 -o "$tools_zip" \
    https://dl.google.com/android/repository/build-tools_r35_linux.zip
fi
if [[ ! -f "$sdk_dir/.platform30-extracted" ]]; then
  unzip -q -o "$platform_zip" -d "$sdk_dir/platform"
  touch "$sdk_dir/.platform30-extracted"
fi
if [[ ! -f "$sdk_dir/.tools35-extracted" ]]; then
  unzip -q -o "$tools_zip" -d "$sdk_dir/build-tools35"
  touch "$sdk_dir/.tools35-extracted"
fi

platform_jar="$(find "$sdk_dir/platform" -type f -name android.jar -print -quit)"
d8_bin="$(find "$sdk_dir/build-tools35" -type f -name d8 -print -quit)"
if [[ -z "$platform_jar" || -z "$d8_bin" ]]; then
  echo "Android SDK platform or d8 missing from $sdk_dir" >&2
  exit 1
fi
chmod +x "$d8_bin"
find "$out_dir/classes" -type f -name '*.class' -delete
find "$out_dir/dex" -type f -name '*.dex' -delete

javac --release 8 -cp "$platform_jar" -d "$out_dir/classes" \
  "$here/src/org/whitecyril/dq03/cecprobe/CecProbeService.java"
mapfile -d '' class_files < <(find "$out_dir/classes" -name '*.class' -print0)
"$d8_bin" --lib "$platform_jar" --min-api 23 --output "$out_dir/dex" \
  "${class_files[@]}"

aapt package -f -M "$here/AndroidManifest.xml" -I "$platform_jar" \
  -F "$out_dir/cec-probe-unsigned.apk"
(cd "$out_dir/dex" && zip -q "$out_dir/cec-probe-unsigned.apk" classes.dex)
zipalign -f 4 "$out_dir/cec-probe-unsigned.apk" "$out_dir/cec-probe-aligned.apk"

keystore="$out_dir/debug.keystore"
if [[ ! -f "$keystore" ]]; then
  keytool -genkeypair -noprompt -keystore "$keystore" \
    -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" \
    -keyalg RSA -keysize 2048 -validity 3650
fi
apksigner sign --ks "$keystore" --ks-key-alias androiddebugkey \
  --ks-pass pass:android --key-pass pass:android \
  --out "$out_dir/cec-probe.apk" "$out_dir/cec-probe-aligned.apk"
apksigner verify --verbose --min-sdk-version 23 "$out_dir/cec-probe.apk"
sha256sum "$out_dir/cec-probe.apk"
echo "Built $out_dir/cec-probe.apk"
