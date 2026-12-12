# VONTAR DQ03 experimental port

Board: EB_D6_H618_EMCP_V2.1. Reported SoC: Allwinner H313/H613.
Stock: Android 10, kernel 4.9.170, 2 GiB RAM, 16 GiB eMMC.
This profile uses the owner's **own** raw `super.img` (2,147,483,648 bytes).
It is distinct from the H96 Max Phoenix firmware.

## First build stage

`build_super.sh` accepts a raw stock DQ03 `super.img` and a compatible
ARM32/Binder64 Android TV ext4 `system.img`. It preserves the DQ03 vendor
and product images, shrinks copies of the filesystems, and builds a raw
2 GiB `super.img`. The script refuses to overwrite existing files.

Run under Linux or WSL with `lpunpack`, `lpmake`, `simg2img`, and
`e2fsprogs` installed:

```bash
./dq03/build_super.sh /mnt/d/Codex/tv_stick/my_dump_clean/super.img \
  /path/to/android-tv-a64-system.img \
  /mnt/d/Codex/tv_stick/dq03-super-test.img
```

This is a **build experiment**, not a flash procedure. The candidate system
has not been verified against the DQ03 vendor interfaces, AVB metadata,
SELinux policy, display stack, Wi-Fi, audio, or IR receiver. Do not substitute
the H96 Max bootloader or Phoenix image. Keep the stock boot, super, and vbmeta
backups. Later stages will test compatibility, apply minimal TV Google
services, and address remote keys and overscan.

## Verified Android TV input (2026-12-10)

Upstream [system.img](https://github.com/lucagoc/H96Max-H313-lineageos/releases/download/v0.0/system.img):
935,559,484 bytes, Android sparse image, SHA-256
`ce360d142cfb1fb8029a55a526add3a97e401a57fdd10159045b115bd3612ed5`.
Expanded size: 1,003,020,288 bytes. 7-Zip archive test passed with one ext4
trailing-data warning. It has not yet been rebuilt with the stock DQ03
vendor/product partitions or boot tested.

## Recovery result

The first test image was written to the **live** `super` block device over ADB.
That disrupted the running Android userspace and left an incomplete image. Do
not write `super` while Android is mounted, over Wi-Fi or USB. A subsequent
`adb push` to `/dev/block/by-name/super` did not restore the block device.

The owner's original `super.img` had SHA-256
`450d4130681a4b86149ec8036841acb0fd788b45f4f4170ff1d23c4a6e65c788`.
The board entered FEL through its internal REC switch and identified as
`soc=00001823(H616)`. MultiX0's H313 FEL eMMC helper read the DQ03 GPT and
partition 4 (`super`, LBA 237568 through 4431871). The
`restore_super_fel.py` script compared all 1024 two-MiB chunks against the
stock image, rewrote differences and verified every written chunk by readback.
It ended with `RESTORE COMPLETE`, exit 0, and stock Android booted again.

This confirms the recovery path for this individual DQ03 board. The next test
image must be written while Android is offline, with a whole-image readback
before normal boot.
