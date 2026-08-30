#!/usr/bin/env python3
"""Build a small bootable ISO (isolinux) with vmlinuz/initrd + ks.cfg.

The stage2 install source stays on the main Rocky ISO (inst.stage2 points at it).
"""
import os
import sys

sys.path.insert(0, r"C:\Users\wexp4\Desktop\OH-WorkSpace\ops-rescue\pylibs")
import pycdlib

BASE = r"C:\Users\wexp4\Desktop\OH-WorkSpace\ops-rescue\isoboot"
ISO_DIR = os.path.join(BASE, "isolinux")
KS_PATH = os.path.join(BASE, "ks.cfg")
OUT = os.path.join(BASE, "boot.iso")

iso = pycdlib.PyCdlib()
iso.new(interchange_level=3, joliet=3, rock_ridge="1.09", vol_ident="OPSBOOT")

iso.add_file(KS_PATH, iso_path="/KS.CFG;1", rr_name="ks.cfg")
iso.add_directory("/ISOLINUX", rr_name="isolinux")
for name in sorted(os.listdir(ISO_DIR)):
    p = os.path.join(ISO_DIR, name)
    if not os.path.isfile(p):
        continue
    iso.add_file(p, iso_path="/ISOLINUX/{0};1".format(name.upper()), rr_name=name)

iso.add_eltorito("/ISOLINUX/ISOLINUX.BIN;1", boot_load_size=4, boot_info_table=True)
iso.write(OUT)
iso.close()
print("written", OUT, os.path.getsize(OUT), "bytes")
