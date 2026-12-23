# OrangeFox for realme Narzo 70 5G and P1 5G

Experimental RE5C86L1 recovery for RMX3869_15.0.0.940(EX01) and RMX3870_15.0.0.940(EX01). Both stock vendor_boot images match the SHA-256 below. The Narzo 70 booted build 51036475964 with storage still locked. The new test adds the VINTF base manifests for service discovery, waits for KeyMint and Gatekeeper before starting Keystore2, and enables recovery logging in memory. **Do not flash without a proven restore path.** Boot and decryption still need hardware confirmation.

**Avoid [build 50851971877](https://github.com/really-yash/ofox_RE5C86L1/actions/runs/50851971877).** Its recovery binary needs `libsysutils.so`, which the image omits. New builds check the bundled arm64 binaries and libraries for missing dependencies before upload. This cannot verify services on the installed vendor partition.

Targets OrangeFox fox_14.1, vendor_boot v4, MT6877, virtual A/B, GKI 6.6.82. The reference template contains the stock platform ramdisk, DTB and an empty recovery slot. **Never flash the template.** Other firmware builds and models are unsupported.

## Android 15 storage test

This branch uses Android 14 based OrangeFox 14.1 to support AIDL Gatekeeper, KeyMint and file-based encryption. It runs the Trustonic services from the installed vendor partition after OrangeFox maps it. It uses the original credential prompt. The four HAL declarations come from the stock recovery. The .940 full OTA matches the saved stock vendor_boot SHA-256. Its vendor/build.prop, three service paths and dependency lists were checked directly. The installed vendor is required to match incremental 1762018389218 and the October 2025 patch. Only the KeyMint and Gatekeeper processes get recovery's paired Binder libraries ahead of the P1 vendor libraries. The remaining vendor paths stay ahead of recovery for the Android 15 C++ runtime. No vendor service binaries are bundled. If storage stays locked, do not wipe data or metadata. Before rebooting, collect just the stage and service status lines with `adb shell 'grep "RE5C86L1 FBE:" /tmp/recovery.log'`. Never send a PIN, pattern, password or encryption keys.

## Scope

The first milestone is a visible 1080×2400 recovery UI, working input and USB diagnostics. There is no standalone recovery partition. The build keeps the installed boot, init_boot and dtbo partitions out of the build target. It uses [tools/pack.py](tools/pack.py) to replace the named recovery fragment and keep the stock DTB, command line, first-stage fstab and kernel modules. See the [Android vendor boot layout](https://source.android.com/docs/core/architecture/partitions/vendor-boot-partitions).

* Display settings use the reported 4095-step backlight and portrait theme. The stock panel and touch modules are in the platform ramdisk. Touch firmware comes from the original recovery. No proprietary touch service has been ported.
* The fstab describes this build's EROFS logical partitions, F2FS data and ext4 metadata. No slot is hardcoded. The build group includes system_dlkm. Do not use this tree to build super or an OTA. The OEM's legacy recovery and preloader aliases are deliberately omitted.
* MTP, haptics, fastbootd, OTA installation, backups and restores are outside the first-boot test. Do not format data if storage appears empty or encrypted.

## Building

Use the manual **OrangeFox RE5C86L1** workflow under Actions, or a clean Linux x86_64 [OrangeFox 14.1 source checkout](https://gitlab.com/OrangeFox/sync) with Python 3.9+ and lz4. From its root run

```sh
git clone -b fox_14.1 https://github.com/really-yash/ofox_RE5C86L1.git device/realme/RE5C86L1
bash device/realme/RE5C86L1/tools/build.sh
```

The wrapper sources the device environment before lunch and builds vendorbootimage. Only consider the validated output at out/target/product/RE5C86L1/vendor_boot.img for further **offline inspection**. Running mka alone leaves an incomplete image without the stock platform modules. Use the wrapper to reassemble both fragments and verify the final image. The installer ZIP is disabled because it would be packaged before the final AVB footer. Ignore intermediate images. The wrapper verifies the hash with avbtool.

Run `python3 tools/verify.py` from the tree to verify the reference or pass a candidate image path to check both. To reproduce the template, run `python3 tools/extract.py /path/to/stock/vendor_boot.img`. The original stock input SHA-256 is `d8cae282d4425621f29b6d3c0d132db17d7bc675ad9e6f1f1e4a7349ef830c9d`. This pins the supplied dump and does not prove OEM authenticity. Passing checks cannot establish bootloader acceptance, AVB compatibility, display, touch or successful boot.

## Before any hardware trial

The dump was captured on slot B and lists virtual A/B copy-on-write partitions. Check the live device for pending updates or merges. Do not test during an update. Confirm the exact model, firmware and slot, back up data and the current matching stock images off-device, and independently verify a restore route that works with Android and recovery unavailable. A vendor_boot image cannot be used as a standalone boot image. No flashing or bootloader changes are automated here.


The build uses automatic parallelism as in [Heppy Singh’s tornado workflow](https://github.com/heppysingh/ofox_tornado/blob/HEAD/.github/workflows/build.yml). No Redmi partition values or binaries are used. The final image has a local hash footer and lacks an OEM signature. The private device dump and complete OEM recovery are excluded.

## Image name and slot selection

Actions packages the validated vendor_boot.img as `ofox.img`. Both filenames represent the same full image. The filename does not choose the slot. [Android fastboot](https://source.android.com/docs/core/ota/ab/ab_implement) targets the current slot by default when the bootloader reports `yes` for `fastboot getvar has-slot:vendor_boot`. If the answer is missing or negative, stop. This image is specific to the RMX3870 firmware above and needs testing on each new build.

## Checking both slots without flashing

The same image is intended for either slot with matching firmware. Before testing, download [check-slots.sh](tools/check-slots.sh) to the P1's Download folder. Review the script, then run it in a shell on the rooted P1 while Android is running.

```sh
su -c 'sh /sdcard/Download/check-slots.sh'
```

The script reports the running and next boot slots, update status, boot flags and partition sizes. It checks both vendor_boot hashes against the supplied dump and compares boot, init_boot and dtbo between A and B. A difference can reflect an older OTA or root modifications. Investigate a HOLD before proceeding. A match cannot prove that recovery will boot or that you can restore the phone. Keep one slot untouched and maintain a separate matching backup. See the [Android A/B slot documentation](https://source.android.com/docs/core/ota/ab/ab_implement).
