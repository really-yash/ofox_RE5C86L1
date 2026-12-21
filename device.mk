$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/compression.mk)

PRODUCT_SHIPPING_API_LEVEL := 34
PRODUCT_TARGET_VNDK_VERSION := 34
PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_BUILD_BOOT_IMAGE := false
PRODUCT_BUILD_VENDOR_BOOT_IMAGE := true
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS += boot dtbo init_boot vendor_boot vbmeta vbmeta_system vbmeta_vendor \
    system system_ext product vendor odm vendor_dlkm odm_dlkm system_dlkm

PRODUCT_PACKAGES += android.hardware.health@2.1-impl android.hardware.health@2.1-service
