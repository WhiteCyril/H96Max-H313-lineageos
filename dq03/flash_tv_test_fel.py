#!/usr/bin/env python3
"""Flash the DQ03 experimental Android TV super partition via a FEL eMMC helper.

Requires MultiX0/wudung-w01-linux/scripts/fel-emmc.py and its matching SPL.
The helper has restored this DQ03 stock super and Android booted afterwards.
Each 2 MiB chunk is read, written only if different, and immediately read back.
A rerun skips chunks which already match.
"""
import hashlib
import importlib.util
import os
from pathlib import Path
import sys
import tempfile

SIZE = 2147483648
START_LBA = 237568
SECTORS = SIZE // 512
CHUNK_SECTORS = 4096
EXPECTED_SHA256 = "0ea69080c2a35a396045bfa7a167de126bfe3df669fff46d3037d9fc0ea4d501"


def fail(message):
    raise SystemExit(message)


def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(4 * 1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def main():
    if len(sys.argv) != 3:
        fail("Usage: sudo python3 flash_tv_test_fel.py TEST_V3_SUPER.IMG FEL-EMMC.PY")
    image = Path(sys.argv[1]).resolve()
    helper = Path(sys.argv[2]).resolve()
    if not image.is_file() or not helper.is_file():
        fail("Missing test image or FEL helper")
    if image.stat().st_size != SIZE:
        fail(f"Wrong image size: {image.stat().st_size}, expected {SIZE}")
    actual_hash = sha256_file(image)
    if actual_hash != EXPECTED_SHA256:
        fail(f"Wrong test-image SHA-256: {actual_hash}")

    spec = importlib.util.spec_from_file_location("fel_emmc_helper", helper)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    print("FEL:", module.check(), flush=True)
    emmc = module.Emmc()
    partitions = module.gpt(emmc)
    if partitions.get(4) != (START_LBA, START_LBA + SECTORS - 1, "super"):
        fail(f"Unexpected super GPT entry: {partitions.get(4)}")
    print("Test-image hash and DQ03 GPT verified; flashing super offline.", flush=True)

    changed = 0
    skipped = 0
    with image.open("rb") as source:
        for index in range(SECTORS // CHUNK_SECTORS):
            lba = START_LBA + index * CHUNK_SECTORS
            wanted = source.read(CHUNK_SECTORS * 512)
            if len(wanted) != CHUNK_SECTORS * 512:
                fail(f"Short input at chunk {index}")
            emmc.cache.clear()
            before = emmc.read(lba, CHUNK_SECTORS)
            if before == wanted:
                skipped += 1
            else:
                with tempfile.NamedTemporaryFile(prefix="dq03-fel-", suffix=".bin") as chunk:
                    chunk.write(wanted)
                    chunk.flush()
                    if not emmc.write(lba, chunk.name):
                        fail(f"FEL write failed at chunk {index}, LBA {lba}")
                emmc.cache.clear()
                after = emmc.read(lba, CHUNK_SECTORS)
                if after != wanted:
                    fail(f"Readback mismatch at chunk {index}, LBA {lba}")
                changed += 1
            if index % 16 == 15 or index == SECTORS // CHUNK_SECTORS - 1:
                print(f"{index + 1}/1024 chunks checked; rewritten={changed}; unchanged={skipped}", flush=True)
    print("FLASH COMPLETE: every chunk matched the verified Android TV test image.", flush=True)


if __name__ == "__main__":
    main()
