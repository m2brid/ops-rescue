#!/usr/bin/env python3
"""Generate an OEMDRV FAT16 disk image containing ks.cfg.

Anaconda auto-detects a volume labelled OEMDRV and uses its ks.cfg,
so no boot parameters are needed for headless unattended install.

Layout tuned so the volume is classified as FAT16 (cluster count > 4085).

Usage:
    python mk-oemdrv.py <ks.cfg> <output.img>
"""
import struct
import sys

BYTES_PER_SECTOR = 512
SECTORS_PER_CLUSTER = 1      # 512-byte clusters -> cluster count stays > 4085
NUM_FATS = 2
ROOT_ENTRIES = 512           # 32 sectors
SECTORS_PER_FAT = 32
RESERVED = 1
TOTAL_SECTORS = 8192         # 4 MiB image

CLUSTER_SIZE = SECTORS_PER_CLUSTER * BYTES_PER_SECTOR


def main():
    ks_path = sys.argv[1]
    out_path = sys.argv[2]
    with open(ks_path, "rb") as f:
        ks = f.read()

    n_clusters = (len(ks) + CLUSTER_SIZE - 1) // CLUSTER_SIZE
    first_cluster = 2
    if n_clusters == 0:
        sys.exit("empty ks.cfg")

    img = bytearray(TOTAL_SECTORS * BYTES_PER_SECTOR)

    # ---- Boot sector / BPB ----
    img[0:3] = b"\xEB\x3C\x90"
    img[3:11] = b"OEMDRV  "
    img[11:13] = struct.pack("<H", BYTES_PER_SECTOR)
    img[13] = SECTORS_PER_CLUSTER
    img[14:16] = struct.pack("<H", RESERVED)
    img[16] = NUM_FATS
    img[17:19] = struct.pack("<H", ROOT_ENTRIES)
    img[19:21] = struct.pack("<H", TOTAL_SECTORS)
    img[21] = 0xF8
    img[22:24] = struct.pack("<H", SECTORS_PER_FAT)
    img[24:26] = struct.pack("<H", 63)
    img[26:28] = struct.pack("<H", 255)
    img[28:32] = struct.pack("<I", 0)
    img[32:36] = struct.pack("<I", TOTAL_SECTORS)
    img[36] = 0x80
    img[37] = 0
    img[38] = 0x29
    img[39:43] = struct.pack("<I", 0x12345678)
    img[43:54] = b"OEMDRV     "
    img[54:62] = b"FAT16   "
    img[510:512] = b"\x55\xAA"

    # ---- FAT tables (chain clusters for ks.cfg) ----
    fat_base = RESERVED * BYTES_PER_SECTOR
    for i in range(NUM_FATS):
        o = fat_base + i * SECTORS_PER_FAT * BYTES_PER_SECTOR
        img[o:o + 2] = struct.pack("<H", 0xFFF8)
        img[o + 2:o + 4] = struct.pack("<H", 0xFFFF)
        for c in range(n_clusters):
            cl = first_cluster + c
            if c == n_clusters - 1:
                val = 0xFFFF          # end of chain
            else:
                val = cl + 1
            img[o + cl * 2:o + cl * 2 + 2] = struct.pack("<H", val)

    # ---- Root directory ----
    root_base = (RESERVED + NUM_FATS * SECTORS_PER_FAT) * BYTES_PER_SECTOR
    img[root_base:root_base + 11] = b"OEMDRV     "   # volume label entry
    img[root_base + 11] = 0x08
    e = root_base + 32                                # ks.cfg entry
    img[e:e + 11] = b"KSCFG   CFG"
    img[e + 11] = 0x20
    img[e + 26:e + 28] = struct.pack("<H", first_cluster)
    img[e + 28:e + 32] = struct.pack("<I", len(ks))

    # ---- Data area ----
    data_base = root_base + ROOT_ENTRIES * 32
    for c in range(n_clusters):
        off = data_base + c * CLUSTER_SIZE
        chunk = ks[c * CLUSTER_SIZE:(c + 1) * CLUSTER_SIZE]
        if len(chunk) < CLUSTER_SIZE:
            chunk = chunk + b"\x00" * (CLUSTER_SIZE - len(chunk))
        img[off:off + CLUSTER_SIZE] = chunk

    with open(out_path, "wb") as f:
        f.write(img)

    print(f"OK: {out_path} ({len(img)} bytes), ks.cfg {len(ks)} bytes, "
          f"{n_clusters} clusters, label=OEMDRV")


if __name__ == "__main__":
    main()
