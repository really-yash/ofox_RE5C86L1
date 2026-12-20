"""Assemble RMX3870 vendor_boot using only OrangeFox's named recovery fragment."""
from pathlib import Path
from struct import pack_into
from tempfile import TemporaryDirectory
import subprocess
import sys

from verify import SIZE, TEMPLATE, TREE, align, files, require, sha256, split


def assemble(reference, recovery):
    (cmdline, dtb, platform), old = split(reference)
    header = bytearray(reference[:4096])
    pack_into('<I', header, 24, len(platform) + len(recovery))
    start = 4096 + align(len(platform) + len(old), 4096) + align(len(dtb), 4096)
    table = bytearray(reference[start:start + 216])
    pack_into('<I', table, 108, len(recovery))

    def page(data):
        return data + bytes(-len(data) % 4096)

    payload = header + page(platform + recovery) + page(dtb) + page(table)
    require(len(payload) <= SIZE - 65536, 'insufficient space for AVB')
    require(split(payload) == ((cmdline, dtb, platform), recovery), 'fragment round trip')
    return payload


def pack(image, avbtool):
    template = (TREE / 'prebuilt/vendor_boot.template').read_bytes()
    require(sha256(template).hexdigest() == TEMPLATE, 'wrong template')
    original, _ = split(template)
    built, recovery = split(image.read_bytes())
    require(built[:2] == original[:2], 'build command line or DTB differs from stock')
    require(files(recovery).get('system/bin/recovery'), 'missing recovery binary')
    print(f'Platform {len(built[2])} -> {len(original[2])} bytes, recovery {len(recovery)} bytes', flush=True)
    with TemporaryDirectory(dir=image.parent) as tmp:
        staged = Path(tmp) / 'vendor_boot.img'
        staged.write_bytes(assemble(template, recovery))
        subprocess.run([avbtool, 'add_hash_footer', '--image', staged,
                        '--partition_size', str(SIZE), '--partition_name', 'vendor_boot',
                        '--hash_algorithm', 'sha256'], check=True)
        subprocess.run([avbtool, 'verify_image', '--image', staged], check=True)
        subprocess.run([sys.executable, TREE / 'tools/verify.py', staged], check=True)
        staged.replace(image)


if __name__ == '__main__':
    pack(Path(sys.argv[1]), sys.argv[2])
