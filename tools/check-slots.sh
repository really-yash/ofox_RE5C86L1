#!/system/bin/sh
# Read-only report for a running Realme P1 5G. Never selects or writes a slot.
PATH=/system/bin:/system/xbin:/vendor/bin
export PATH
stock=d8cae282d4425621f29b6d3c0d132db17d7bc675ad9e6f1f1e4a7349ef830c9d
expected='RMX3870_15.0.0.940(EX01)'

if [ "$(id -u)" != 0 ]; then
    echo 'Root required to read the two vendor_boot partitions.'
    exit 1
fi

query() {
    value=$(timeout 6 bootctl "$@" 2>/dev/null) || value=
    echo "${value:-unknown}"
}

digest() {
    result=$(sha256sum "/dev/block/by-name/$1" 2>/dev/null) || return 1
    echo "${result%% *}"
}

model=$(getprop ro.product.model)
device=$(getprop ro.product.device)
build=$(getprop ro.build.display.id)
echo "$model $device $build"
if [ "$model/$device" != RMX3870/RE5C86L1 ]; then
    echo 'STOP: unexpected device.'
    exit 1
fi

lock=$(getprop ro.boot.vbmeta.device_state)
suffix=$(getprop ro.boot.slot_suffix)
current=$(query get-current-slot)
next=$(query get-active-boot-slot)
merge=$(query get-snapshot-merge-status)
echo "Bootloader=$lock  Android=$suffix  running=$current  next=$next (0=A 1=B)"
echo "Snapshot=$merge"
hold=0
[ "$build" = "$expected" ] && [ "$lock" = unlocked ] && [ "$merge" = none ] || hold=1
case "$suffix/$current/$next" in
    _a/0/0|_b/1/1) ;;
    *) hold=1 ;;
esac

for slot in a b; do
    if [ "$slot" = a ]; then index=0; else index=1; fi
    bootable=$(query is-slot-bootable "$index")
    good=$(query is-slot-marked-successful "$index")
    size=$(blockdev --getsize64 "/dev/block/by-name/vendor_boot_$slot" 2>/dev/null) || size=unknown
    hash=$(digest "vendor_boot_$slot") || hash=unreadable
    match=different
    if [ "$hash" = unreadable ]; then match=unknown
    elif [ "$hash" = "$stock" ]; then match=match
    fi
    echo "Slot $slot bootable=$bootable successful=$good vendor_boot=$size stock=$match"
    [ "$match" = match ] || echo "  vendor_boot_$slot SHA256=$hash"
    [ "$bootable/$good/$size/$match" = 1/1/67108864/match ] || hold=1
done

for part in boot init_boot dtbo; do
    if a=$(digest "${part}_a") && b=$(digest "${part}_b"); then
        if [ "$a" = "$b" ]; then echo "$part A/B identical"; continue; fi
        echo "$part A/B differ"
    else
        echo "$part A/B unreadable"
    fi
    hold=1
done

if [ "$hold" = 1 ]; then
    echo 'HOLD: differences or unknowns need review. Do not flash.'
    exit 1
fi
echo 'Both vendor_boot copies match the dump. Hardware boot and restore remain untested.'
