"""Refresh the DTB, platform-only template and touch files from the pinned dump."""
from pathlib import Path
from pack import assemble
import subprocess
import sys

from verify import TREE, STOCK, files, require, sha256, split


def extract(stock):
    require(sha256(stock).hexdigest() == STOCK, 'wrong RMX3870 vendor_boot')
    (_, dtb, _), recovery = split(stock)
    # Keep both v4 entries for the final recovery replacement.
    # Use an empty newc archive in place of the OEM recovery. No OEM AVB footer.
    trailer = b'070701' + b'00000000' * 11 + b'0000000b00000000TRAILER!!!\0'
    empty = subprocess.check_output(['lz4', '-l', '-c'], input=trailer.ljust(512, b'\0'))
    template = assemble(stock, empty)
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
