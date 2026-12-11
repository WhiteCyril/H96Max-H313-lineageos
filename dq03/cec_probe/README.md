# DQ03 HDMI-CEC vendor command probe

The LG 32LB530U-ZA sends repeated HDMI-CEC `Vendor Command` (opcode
`0x89`) messages to the DQ03. Android 11 currently sends `Feature Abort`
with reason `0x01` because no vendor listener is registered. This small
diagnostic service registers a playback-device vendor listener and logs the
unredacted payload to `logcat`. It does not guess or send an LG response.
Registration may stop the automatic feature-abort reply; that is the first
compatibility experiment.

## Build on Debian 13

Install `default-jdk-headless aapt apksigner zip zipalign unzip curl`.
Run `bash dq03/cec_probe/build.sh` from the repository. The script obtains
Android SDK Platform 30 and Build Tools 30.0.3 from `dl.google.com`, then
builds and verifies `~/DQ03/cec-probe-build/cec-probe.apk`. It creates a
local debug signing key under the same build directory.

## Install after reviewing the APK

The app requests `android.permission.HDMI_CEC`, a privileged permission.
A regular `adb install` cannot grant it. On this userdebug DQ03, use the
working `adb remount` overlayfs setup. Do **not** write to the live super
block device.

```bash
adb root
adb remount
adb shell mkdir -p /system/priv-app/DQ03CecProbe
adb push ~/DQ03/cec-probe-build/cec-probe.apk /system/priv-app/DQ03CecProbe/DQ03CecProbe.apk
adb push dq03/cec_probe/privapp-permissions-cecprobe.xml /system/etc/permissions/
adb shell chmod 644 /system/priv-app/DQ03CecProbe/DQ03CecProbe.apk /system/etc/permissions/privapp-permissions-cecprobe.xml
adb shell restorecon -R /system/priv-app/DQ03CecProbe
adb shell restorecon /system/etc/permissions/privapp-permissions-cecprobe.xml
adb reboot
```

After reconnecting, check `adb shell pm path org.whitecyril.dq03.cecprobe`
and verify that `android.permission.HDMI_CEC: granted=true` appears in
`adb shell dumpsys package org.whitecyril.dq03.cecprobe`. Start the
service and read the log:

```bash
adb shell am startservice -n org.whitecyril.dq03.cecprobe/.CecProbeService
adb shell logcat -d -s DQ03CecProbe:I '*:S'
```

Toggle SIMPLINK on the LG, select HDMI 2, then inspect the latest probe
and HDMI service logs. If the service reports a hidden-API access error,
diagnose that before changing the device's hidden-API policy.

The service has no boot receiver. To stop it, run
`adb shell am force-stop org.whitecyril.dq03.cecprobe`. The installation
and permission XML can be removed from the overlay after the experiment;
reboot afterward.
