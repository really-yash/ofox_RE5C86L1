#!/usr/bin/env bash
# Run from the root of a clean fox_14.1 checkout.
tree=device/realme/RE5C86L1
export LC_ALL=C
export FOX_BUILD_DEVICE=RE5C86L1
export ALLOW_MISSING_DEPENDENCIES=true
python3 "$tree/tools/verify.py" || exit 1
# The vendor partition is available just before recovery starts FBE.
pm=bootable/recovery/partitionmanager.cpp
if ! grep -q 'StartP1Trustonic' "$pm"; then
    patch --batch --forward --fuzz=0 -p1 < "$tree/tools/trustonic.patch" || exit 1
fi
# Reject a stale or partially patched checkout before compiling.
grep -q 'recovery.p1.start_keystore' "$pm" &&
    patch --batch --dry-run --fuzz=0 -R -p1 < "$tree/tools/trustonic.patch" || exit 1
grep -q 'aidl/android/hardware/gatekeeper/IGatekeeper.h' system/vold/Decrypt.cpp || {
    echo "Missing AIDL Gatekeeper support in system/vold" >&2
    exit 1
}
# The upstream script ends with an optional file test that can return 1.
source build/envsetup.sh
declare -F lunch mka gettop >/dev/null && [[ -n "$FOX_MANIFEST_ROOT" ]] || {
    echo "OrangeFox build environment missing" >&2
    exit 1
}
source "$tree/vendorsetup.sh" || exit 1
lunch twrp_RE5C86L1-ap2a-eng || exit 1
grep -q 'FOX_DISABLE_UPDATEZIP="1"' /tmp/RE5C86L1/fox_env.sh || {
    echo "Refusing to build with the pre-footer ZIP enabled" >&2
    exit 1
}
mka -j"${OFOX_BUILD_JOBS:-$(nproc)}" vendorbootimage || exit 1
image="$ANDROID_PRODUCT_OUT/vendor_boot.img"
python3 "$tree/tools/pack.py" "$image" "$ANDROID_HOST_OUT/bin/avbtool"
