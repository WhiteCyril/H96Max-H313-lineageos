#!/usr/bin/env bash
# Build an experimental DQ03 super image without replacing the stock bootloader.
set -euo pipefail
export PATH="/usr/sbin:/sbin:$PATH"

usage() {
  echo "Usage: $0 <DQ03-stock-super.img> <Android-TV-system.img> <output-super.img>" >&2
  exit 2
}
[[ $# == 3 ]] || usage
repo_root=$(cd "$(dirname "$0")/.." && pwd)
stock=$(realpath "$1")
tv=$(realpath "$2")
output=$(realpath -m "$3")
[[ -f "$stock" && -f "$tv" ]] || usage
[[ "$output" != "$stock" && "$output" != "$tv" ]] || { echo "Output must differ from inputs" >&2; exit 1; }
[[ ! -e "$output" ]] || { echo "Output already exists: $output" >&2; exit 1; }
for tool in lpmake simg2img file stat cp e2fsck debugfs sha256sum; do
  command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done

super_size=$(stat -c %s "$stock")
[[ "$super_size" == 2147483648 ]] || { echo "Expected DQ03 raw super to be 2147483648 bytes, got $super_size" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/stock"
if command -v lpunpack >/dev/null 2>&1; then
  lpunpack "$stock" "$tmp/stock"
else
  python3 "$repo_root/lib/lpunpack/lpunpack.py" "$stock" "$tmp/stock"
fi
mapfile -t found < <(find "$tmp/stock" -maxdepth 1 -type f -name '*.img' -printf '%f\n' | sort)
expected=(product.img system.img vendor.img)
[[ "${found[*]}" == "${expected[*]}" ]] || { echo "Unexpected stock partitions: ${found[*]}" >&2; exit 1; }

for part in product vendor; do
  cp --sparse=always "$tmp/stock/$part.img" "$tmp/$part.img"
done
# DQ03 Android 10 product carries its own SystemUI APK, while the Android TV
# system image has SystemUI in system_ext. Remove only the conflicting APK
# from the copied product; the stock backup remains untouched.
debugfs -w -R "rm /priv-app/SystemUI/SystemUI.apk" "$tmp/product.img" >/dev/null
if file -b "$tv" | grep -qi 'Android sparse image'; then
  simg2img "$tv" "$tmp/system.img"
else
  cp --sparse=always "$tv" "$tmp/system.img"
fi
# Operate on copies only. Keep filesystem sizes unchanged; Android images may
# use ext4 shared blocks, which resize2fs cannot safely shrink.
# Repair only the product copy that debugfs modified. Preserve system and vendor
# byte-for-byte so their hashes can be compared with the source images.
e2fsck -fy "$tmp/product.img" >/dev/null || { rc=$?; [[ $rc == 1 ]] || exit "$rc"; }
e2fsck -fn "$tmp/product.img" >/dev/null
for part in system vendor; do
  e2fsck -fn "$tmp/$part.img" >/dev/null
done

args=(--metadata-size 65536 --super-name super --metadata-slots 2
      --device "super:$super_size" --group "sb:2139095040" --output "$output")
total=0
for part in product system vendor; do
  size=$(stat -c %s "$tmp/$part.img")
  total=$((total + size))
  args+=(--partition "$part:readonly:$size:sb" --image "$part=$tmp/$part.img")
  printf '%s: %s bytes\n' "$part" "$size"
done
# lpmake checks the exact fit, including metadata and alignment.
echo "Partition total: $total / 2139095040 group bytes"
lpmake "${args[@]}"
[[ $(stat -c %s "$output") == "$super_size" ]] || { echo "Unexpected output size" >&2; exit 1; }
sha256sum "$output"
echo "Experimental image created. Do not flash until boot/vendor/AVB compatibility has been reviewed."
