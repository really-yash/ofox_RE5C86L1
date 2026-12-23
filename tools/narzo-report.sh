#!/system/bin/sh
# From a computer with the phone in OrangeFox: adb shell sh < narzo-report.sh
# No mounts, service starts, key reads or partition writes.
PATH=/system/bin:/sbin
export PATH
if [ ! -f /tmp/recovery.log ]; then
    echo "Android model: $(getprop ro.product.model)"
    echo "Android build: $(getprop ro.build.display.id)"
    echo 'Recovery log unavailable. Run again while OrangeFox is open.'
    exit 1
fi
rc=/init.recovery.mt6877.rc
if ! grep -q 'service vendor.keymint-trustonic ' "$rc" 2>/dev/null; then
    echo 'This recovery does not have the expected MT6877 Trustonic service.'
    exit 1
fi

echo 'OrangeFox MT6877 service report'
for s in mobicore vendor.keymint-trustonic vendor.gatekeeper-default keystore2 servicemanager logd; do
    state=$(getprop "init.svc.$s")
    launched=no
    if [ -n "$(getprop "ro.boottime.$s")" ]; then launched=yes; fi
    printf '%s %s (started=%s)\n' "$s" "$state" "$launched"
done
echo "Trustonic ready: $(getprop ro.vendor.trustonic.ready)"
awk '$2=="/metadata" || $2=="/mnt/vendor/persist" || $2=="/vendor" || $2=="/data" {
    split($4,opt,","); print $2, $3, opt[1]
}' /proc/mounts
if [ -r /vendor/build.prop ]; then
    grep -E '^ro.vendor.build.(version.incremental|security_patch)=' /vendor/build.prop
fi
for node in /dev/mobicore /dev/mobicore-user; do
    if [ -c "$node" ]; then ls -l "$node"; else echo "$node missing"; fi
done
for lib in libbinder.so libbinder_ndk.so; do
    p=/dev/p1-binder/$lib
    if [ -r "$p" ]; then echo "$p -> $(readlink "$p")"; else echo "$p missing"; fi
done

# Use the built-in linker's dependency listing, never invoke the HAL itself.
list_deps() {
    svc=$1
    bin=$2
    if [ ! -r "$bin" ]; then echo "$svc missing binary"; return; fi
    if [ ! -x /system/bin/linker64 ]; then echo 'linker64 missing'; return; fi
    libs=$(awk -v s="$svc" '$1=="service" {keep=($2==s)}
        keep && $1=="setenv" && $2=="LD_LIBRARY_PATH" {print $3;exit}' "$rc")
    if [ -z "$libs" ]; then echo "$svc library path unavailable"; return; fi
    result=$(LD_LIBRARY_PATH="$libs" /system/bin/linker64 --list "$bin" 2>&1)
    status=$?
    echo "$svc linker --list status=$status"
    printf '%s\n' "$result" | grep -iE 'cannot link|cannot locate|not found|denied|error:|libbinder(_ndk)?\.so|libc\+\+\.so' | head -5
}
list_deps vendor.keymint-trustonic /vendor/bin/hw/android.hardware.security.keymint@3.0-service.trustonic_norkp
list_deps vendor.gatekeeper-default /vendor/bin/hw/android.hardware.gatekeeper-service.trustonic

# Filter out credential prompts and unrelated messages.
events() {
    awk '{
        line=tolower($0)
        if (line !~ /keymint|gatekeeper|keystore2|mobicore|libmcclient/) next
        if (line ~ /password|credential|pin code|keystore alias|key blob|\/data\//) next
        if (line ~ /cannot link executable|cannot locate symbol|library .*not found|failed to register service|failed to create service|avc:.*denied|panicked at/) {
            if (++count<=5) print substr($0,1,220)
        } else if (line ~ /received signal|exited with status/ && line !~ /keystore2/ && ++exits<=3) {
            print substr($0,1,180)
        }
    }'
}
dmesg 2>/dev/null | events
events < /tmp/recovery.log
if [ "$(getprop init.svc.logd)" = running ]; then
    timeout 4 logcat -b main -b system -b crash -d -t 500 2>/dev/null | events
else
    echo 'logd unavailable. Service crash messages may be missing.'
fi
