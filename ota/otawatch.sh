#!/system/bin/sh
# Keeps Boox's updater from rebooting the device right after an OTA is installed,
# so the new boot image can be patched with Magisk before the first boot.
#
# Run as root in the background before tapping "Upgrade":
#   su -c 'setsid nohup sh /data/local/tmp/otawatch.sh >/dev/null 2>&1 </dev/null &'
# Log: /data/local/tmp/otawatch.log
#
# The updater (com.onyx.android.onyxotaservice) decrypts update.upx to
# /data/local/assets/update.zip, hands it to update_engine, and reboots as soon as
# update_engine is done. Once update_engine has the zip open, this script force-stops
# the updater. update_engine keeps installing in the background; nothing reboots.
LOG=/data/local/tmp/otawatch.log
ZIP=/data/local/assets/update.zip
PKG=com.onyx.android.onyxotaservice
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> $LOG; }
log "watcher start (pid $$)"
seen=0; idle=0; n=0
while [ $n -lt 21600 ]; do            # gives up after about 3 hours
    n=$((n + 1))
    UE=$(pidof update_engine)
    if [ -n "$UE" ] && ls -l /proc/$UE/fd 2>/dev/null | grep -q "$ZIP"; then
        [ $seen = 0 ] && log "update_engine opened $ZIP (pid $UE)"
        seen=1; idle=0
        if pidof $PKG >/dev/null; then am force-stop $PKG; log "stopped $PKG"; fi
    elif [ $seen = 1 ]; then
        # update_engine is done with the zip; keep the updater down for another minute
        if pidof $PKG >/dev/null; then am force-stop $PKG; log "stopped $PKG"; fi
        idle=$((idle + 1))
        if [ $idle -ge 120 ]; then log "update_engine closed $ZIP; watcher exit"; break; fi
    fi
    sleep 0.5
done
log "watcher end"
