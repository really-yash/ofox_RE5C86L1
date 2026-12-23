"""Check RMX3870 reference files and, optionally, an OrangeFox vendor_boot."""
from hashlib import sha256
from pathlib import Path
from xml.etree import ElementTree as ET
from struct import unpack_from
import subprocess
import sys

TREE = Path(__file__).resolve().parents[1]
STOCK = 'd8cae282d4425621f29b6d3c0d132db17d7bc675ad9e6f1f1e4a7349ef830c9d'
TEMPLATE = '784fcedd41f7380e234d5e4a2399294b4de16933983c6cb221f1015d194904ae'
TOUCH = '266c7054fab883182cff2c8d239f62cd7c674443c5c923c44a4a12f4aab68249'
SIZE = 67108864


def require(ok, message):
    if not ok:
        raise SystemExit('FAIL: ' + message)


def align(n, size):
    return (n + size - 1) // size * size


def split(blob):
    require(4096 <= len(blob) <= SIZE, 'vendor_boot size')
    h = unpack_from('<8s5I2048sI16sIIQ4I', blob)
    require(h[:5] == (b'VNDRBOOT', 4, 4096, 0x40080000, 0x51100000), 'header or addresses')
    require(h[7:] == (0x47c80000, bytes(16), 2128, 228611, 0x47c80000,
                      216, 2, 108, 0), 'DTB, ramdisk count or bootconfig')
    dt = 4096 + align(h[5], 4096)
    table = dt + align(h[10], 4096)
    require(table + 4096 <= len(blob), 'truncated image')
    base, off, kind, name, ids = unpack_from('<III32s64s', blob, table)
    require((off, kind, name, ids) == (0, 1, bytes(32), bytes(64)), 'platform entry')
    rec, off, kind, name, ids = unpack_from('<III32s64s', blob, table + 108)
    require((off, kind, name.rstrip(b'\0'), ids) == (base, 2, b'recovery', bytes(64))
            and rec > 0 and base + rec == h[5], 'recovery entry')
    return (h[6], blob[dt:dt+h[10]], blob[4096:4096+base]), blob[4096+base:4096+h[5]]


def files(fragment):
    require(fragment.startswith(b'\x02\x21\x4c\x18'), 'expected legacy LZ4')
    data = subprocess.check_output(['lz4', '-dc'], input=fragment)
    entries = {}
    pos = 0
    while True:
        require(data[pos:pos+6] == b'070701', 'invalid newc archive')
        fields = [int(data[pos+i:pos+i+8], 16) for i in range(6, 110, 8)]
        end = pos + 110 + fields[11]
        path = data[pos+110:end-1].decode().removeprefix('./')
        if path == 'TRAILER!!!':
            return entries
        start = align(end, 4)
        end = start + fields[6]
        require(end <= len(data) and path not in entries, 'truncated or duplicate ' + path)
        entries[path] = data[start:end]
        pos = align(end, 4)


def needed(elf):
    """Read DT_NEEDED without executing any target code."""
    # Android can strip section headers. Walk the program headers instead.
    phoff = unpack_from('<Q', elf, 32)[0]
    size, count = unpack_from('<HH', elf, 54)
    require(size == 56 and phoff + size * count <= len(elf), 'invalid ELF program headers')
    headers = [unpack_from('<II6Q', elf, phoff + i * size) for i in range(count)]
    for kind, _, offset, _, _, length, _, _ in headers:
        if kind != 2:  # PT_DYNAMIC
            continue
        require(offset + length <= len(elf) and length % 16 == 0, 'invalid ELF dynamic table')
        names = []
        strings = None
        for pos in range(offset, offset + length, 16):
            tag, value = unpack_from('<qQ', elf, pos)
            if tag == 0:
                break
            if tag == 1:  # DT_NEEDED
                names.append(value)
            if tag == 5:  # DT_STRTAB is a virtual address
                strings = value
        if not names:
            continue
        require(strings is not None, 'missing ELF string table')
        for segment, _, start, addr, _, length, _, _ in headers:
            if segment == 1 and addr <= strings < addr + length:  # PT_LOAD
                base = start + strings - addr
                for name in names:
                    end = elf.find(b'\0', base + name, start + length)
                    require(end > base + name, 'invalid ELF dependency name')
                    yield elf[base + name:end].decode('ascii')
                return
        require(False, 'unmapped ELF string table')


def check_libraries(image):
    # Recovery must start before it can mount the installed system or vendor.
    paths = {p for p, data in image.items() if p.startswith(('system/bin/', 'system/lib64/'))
             and data.startswith(b'\x7fELF\x02\x01') and data[18:20] == b'\xb7\x00'}
    for name in ('init', 'recovery', 'adbd', 'keystore2', 'servicemanager', 'logd'):
        require('system/bin/' + name in paths, 'missing arm64 executable ' + name)
    missing = [f'{p} needs {lib}' for p in sorted(paths) for lib in needed(image[p])
               if 'system/lib64/' + lib not in paths]
    require(not missing, 'missing recovery libraries: ' + ', '.join(missing))
    print(f'Checked shared library dependencies of {len(paths)} arm64 recovery files')


def check_startup(image):
    # The normal service manager reads the fragment directories only when
    # their base manifests are present, including before vendor is mounted.
    for partition, kind in [('system', 'framework'), ('vendor', 'device')]:
        path = partition + '/etc/vintf/manifest.xml'
        require(image.get(path), 'missing ' + path)
        root = ET.fromstring(image[path])
        require(root.tag == 'manifest' and root.get('type') == kind and
                root.get('version') == '8.0', 'invalid ' + path)
    path = 'system/etc/vintf/manifest/android.system.keystore2-service.xml'
    require(image.get(path), 'missing Keystore2 declaration')
    service = ET.fromstring(image[path])
    require(service.findtext('hal/name') == 'android.system.keystore2' and
            service.findtext('hal/interface/name') == 'IKeystoreService' and
            service.findtext('hal/interface/instance') == 'default', 'Keystore2 instance')
    ks = image['system/etc/init/keystore2.rc'].decode().splitlines()
    require('on property:recovery.p1.start_keystore=1' in ks and 'on late-init' not in ks
            and '    disabled' in ks and '    oneshot' in ks
            and b'recovery.p1.start_keystore' in image['system/bin/recovery'],
            'incorrect Keystore2 startup order')
    logd = image.get('init.recovery.logd.rc', b'')
    for socket in (b'logd', b'logdr', b'logdw'):
        require(b'socket ' + socket + b' ' in logd, 'missing logd socket ' + socket.decode())
    print('Verified VINTF manifests, Keystore2 trigger and logd sockets')


def main():
    stock = (TREE / 'prebuilt/vendor_boot.template').read_bytes()
    require(sha256(stock).hexdigest() == TEMPLATE, 'template SHA-256 mismatch')
    original, recovery = split(stock)
    require(original[1] == (TREE / 'prebuilt/dtb').read_bytes(), 'prebuilt DTB mismatch')
    modules = files(original[2])
    load = modules['lib/modules/modules.load.recovery'].decode().split()
    for module in load:
        require('lib/modules/' + module in modules, 'missing ' + module)
    require(not files(recovery), 'expected an empty recovery slot')
    root = TREE / 'recovery/root'
    firmware = {}
    hashes = sha256()
    for f in sorted((root / 'vendor/firmware/tp').rglob('*')):
        if f.is_file():
            path = str(f.relative_to(root))
            firmware[path] = f.read_bytes()
            hashes.update(path.encode() + b'\0' + sha256(firmware[path]).digest())
    require(len(firmware) == 92 and hashes.hexdigest() == TOUCH, 'touch firmware inventory')
    print(f'Reference verified: {len(load)} modules, {len(firmware)} touch files')
    if len(sys.argv) == 1:
        return
    candidate = Path(sys.argv[1]).read_bytes()
    require(len(candidate) == SIZE and candidate[-64:-60] == b'AVBf', 'missing or misplaced AVB footer')
    payload, offset, length = unpack_from('>QQQ', candidate, len(candidate) - 52)
    require(0 < payload <= offset and offset + length <= SIZE - 64 and length >= 256
            and candidate[offset:offset+4] == b'AVB0', 'invalid vbmeta range')
    require(unpack_from('>I', candidate, offset + 28)[0] == 0 and
            unpack_from('>QII', candidate, offset + 112) == (0, 0, 0),
            'unexpected AVB algorithm, rollback or flags')
    preserved, changed = split(candidate[:payload])
    require(original == preserved, 'command line, DTB or platform ramdisk changed')
    require(changed != recovery, 'recovery placeholder still present')
    image = files(changed)
    check_startup(image)
    check_libraries(image)
    for path in ('init', 'system/bin/init', 'system/bin/recovery', 'init.recovery.service.rc',
                 'system/bin/keystore2', 'system/etc/init/keystore2.rc', 'system/bin/adbd',
                 'twres/ui.xml', 'twres/pages/customization.xml'):
        require(image.get(path), 'missing ' + path)
    require(b'/dev/p1-binder/libbinder_ndk.so' in image['system/bin/recovery'],
            'P1 Trustonic startup hook missing or stale')
    require(b'ro.vendor.build.security_patch=2025-10-01' in image['prop.default'].splitlines(),
            'wrong RMX3870 .940 vendor patch level')
    rc = image['init.recovery.mt6877.rc'].decode()
    for name in ('libbinder.so', 'libbinder_ndk.so'):
        require(image.get('system/lib64/' + name) and
                f'    symlink /system/lib64/{name} /dev/p1-binder/{name}' in rc.splitlines(),
                'missing P1 Binder link ' + name)
    for service in ('vendor.keymint-trustonic', 'vendor.gatekeeper-default'):
        stanza = rc.split('service ' + service + ' ', 1)[-1].split('\n\n', 1)[0]
        require('    setenv LD_LIBRARY_PATH /dev/p1-binder:/vendor/lib64:/vendor/lib64/hw:/system/lib64'
                in stanza.splitlines(), 'wrong library order for ' + service)
    manifests = list((root / 'vendor/etc/vintf/manifest').glob('*trustonic*.xml'))
    require(len(manifests) == 4, 'Trustonic manifest count')
    for manifest in manifests:
        path = str(manifest.relative_to(root))
        require(image.get(path) == manifest.read_bytes(), 'HAL declaration ' + path)
    for path, value in firmware.items():
        require(image.get(path) == value, 'built firmware ' + path)
    for target, local in [('system/etc/recovery.fstab', 'recovery.fstab'),
                          ('init.recovery.mt6877.rc', 'recovery/root/init.recovery.mt6877.rc')]:
        require(image.get(target) == (TREE / local).read_bytes(), 'wrong ' + target)
    require(not any(p.startswith('lib/modules/') for p in image), 'module overlay')
    print('Layout checks passed. Boot and AVB acceptance untested.')
    print('SHA-256:', sha256(candidate).hexdigest())


if __name__ == '__main__':
    main()
