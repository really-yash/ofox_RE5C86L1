# Source from the OrangeFox root before lunch so fox_env.sh records these settings.
export FOX_BUILD_DEVICE=RE5C86L1
export FOX_TARGET_DEVICES=RE5C86L1
export FOX_VIRTUAL_AB_DEVICE=1
export FOX_VENDOR_BOOT_RECOVERY=1
# tools/pack.py handles the v4 fragments and final AVB footer.
unset FOX_REFERENCE_VENDOR_BOOT_IMAGE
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
