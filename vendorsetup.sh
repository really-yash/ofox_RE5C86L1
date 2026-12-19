# Source from the OrangeFox root before lunch so fox_env.sh records the reference.
export FOX_BUILD_DEVICE=RE5C86L1
export FOX_TARGET_DEVICES=RE5C86L1
export FOX_VIRTUAL_AB_DEVICE=1
export FOX_VENDOR_BOOT_RECOVERY=1
export FOX_REFERENCE_VENDOR_BOOT_IMAGE="$(gettop)/device/realme/RE5C86L1/prebuilt/vendor_boot.template"
# The reference is repacked before the final AVB footer is added.
export FOX_DISABLE_UPDATEZIP=1
export OF_DYNAMIC_FULL_SIZE=15032385536
export OF_NO_REFLASH_CURRENT_ORANGEFOX=1
export OF_NO_SPLASH_CHANGE=1
export OF_USE_LZ4_COMPRESSION=1
export OF_SCREEN_H=2400
export OF_STATUS_H=100
export OF_HIDE_NOTCH=1
export OF_CLOCK_POS=0
export FOX_EXCLUDE_NANO_EDITOR=1
export FOX_REMOVE_AAPT=1
