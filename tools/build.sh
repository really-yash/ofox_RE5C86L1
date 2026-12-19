#!/usr/bin/env bash
# Run from the root of a clean fox_12.1 checkout.
tree=device/realme/RE5C86L1
export LC_ALL=C
export FOX_BUILD_DEVICE=RE5C86L1
export ALLOW_MISSING_DEPENDENCIES=true
python3 "$tree/tools/verify.py" || exit 1
# fox_12.1 uses AID_MEDIA_RW even without the MTP/crypto includes.
pm=bootable/recovery/partitionmanager.cpp
if grep -qw AID_MEDIA_RW "$pm" && ! grep -Fq '#include <private/android_filesystem_config.h>' "$pm"; then
    sed -i '0,/^#include <stdio.h>$/s|^#include <stdio.h>$|#include <private/android_filesystem_config.h>\n&|' "$pm" || exit 1
    grep -Fq '#include <private/android_filesystem_config.h>' "$pm" || exit 1
fi
# The upstream script ends with an optional file test that can return 1.
source build/envsetup.sh
declare -F lunch mka gettop >/dev/null && [[ -n "$FOX_MANIFEST_ROOT" ]] || {
    echo "OrangeFox build environment missing" >&2
    exit 1
}
source "$tree/vendorsetup.sh" || exit 1
lunch twrp_RE5C86L1-eng || exit 1
grep -Fq "$FOX_REFERENCE_VENDOR_BOOT_IMAGE" /tmp/RE5C86L1/fox_env.sh || {
    echo "Reference hook missing from the lunch environment" >&2
    exit 1
}
grep -q 'FOX_DISABLE_UPDATEZIP="1"' /tmp/RE5C86L1/fox_env.sh || {
    echo "Refusing to build with the pre-footer ZIP enabled" >&2
    exit 1
}
mka vendorbootimage || exit 1
image="$ANDROID_PRODUCT_OUT/vendor_boot.img"
# OrangeFox repacks the template after AOSP's initial signing step. Recreate
# the local hash footer for the final contents. No OEM signing keys are used.
"$ANDROID_HOST_OUT/bin/avbtool" add_hash_footer --image "$image" \
    --partition_size 67108864 --partition_name vendor_boot --hash_algorithm sha256 || exit 1
"$ANDROID_HOST_OUT/bin/avbtool" verify_image --image "$image" || exit 1
python3 "$tree/tools/verify.py" "$image"
