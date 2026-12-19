"""Refresh the DTB, platform-only template and touch files from the pinned dump."""
from pathlib import Path
from struct import pack_into
import subprocess
import sys

from verify import TREE, STOCK, files, require, sha256, split


def page(data):
    return data + bytes(-len(data) % 4096)


def extract(stock):
    require(sha256(stock).hexdigest() == STOCK, 'wrong RMX3870 vendor_boot')
    (_, dtb, platform), recovery = split(stock)
    # Keep both v4 entries so the OrangeFox reference hook targets "recovery".
    # Use an empty newc archive in place of the OEM recovery. No OEM AVB footer.
    trailer = b'070701' + b'00000000' * 11 + b'0000000b00000000TRAILER!!!\0'
    empty = subprocess.check_output(['lz4', '-l', '-c'], input=trailer.ljust(512, b'\0'))
    header = bytearray(stock[:4096])
    pack_into('<I', header, 24, len(platform) + len(empty))
    start = 4096 + len(page(platform + recovery)) + len(page(dtb))
    table = bytearray(stock[start:start + 216])
    pack_into('<I', table, 108, len(empty))
    template = header + page(platform + empty) + page(dtb) + page(table)
    require(split(template)[0] == split(stock)[0] and not files(empty), 'template layout')
    (TREE / 'prebuilt/vendor_boot.template').write_bytes(template)
    (TREE / 'prebuilt/dtb').write_bytes(dtb)
    for path, data in files(recovery).items():
        if path.startswith('vendor/firmware/tp/') and data:
            dest = TREE / 'recovery/root' / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)


if __name__ == '__main__':
    extract(Path(sys.argv[1]).read_bytes())
