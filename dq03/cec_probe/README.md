# DQ03 HDMI-CEC vendor command probe

The LG 32LB530U-ZA sends repeated HDMI-CEC `Vendor Command` (opcode
`0x89`) messages to the DQ03. Android 11 currently sends `Feature Abort`
with reason `0x01` because no vendor listener is registered. This small
diagnostic service registers a playback-device vendor listener and logs the
unredacted payload to `logcat`. Version 0.4 responds only to LG TV address 0
without a vendor ID: `01` gets `02 05`, and any two-byte `04 xx` connection request (including `04 00` and
`04 04`) gets `05 01`. These
responses match the working libCEC exchange recorded in
https://github.com/lineage-rpi/android_kernel_brcm_rpi/issues/36 . The app
does not handle `Give Deck Status`; Android may still send `Feature Abort`.
This is a compatibility experiment, not confirmed SIMPLINK support.

## Build on Debian 13

Install `default-jdk-headless aapt apksigner zip zipalign unzip curl`.
Run `bash dq03/cec_probe/build.sh` from the repository. The script obtains
Android SDK Platform 30 and Build Tools 35 from `dl.google.com`, then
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
and HDMI service logs. Version 0.4 also accepts an explicit One Touch Play
request to advertise DQ03 as the active HDMI source (it may wake the TV or
switch its input):

```bash
adb shell am startservice -a org.whitecyril.dq03.cecprobe.ACTIVATE -n org.whitecyril.dq03.cecprobe/.CecProbeService
adb shell logcat -d -s DQ03CecProbe:I '*:S' | tail -n 15
adb shell dumpsys hdmi_control | grep -E 'mActiveSource|mIsActiveSource' | head
```
 Confirm that `Sent LG vendor response` appears and
that `dumpsys hdmi_control` records outgoing `Vendor Command` messages.
If Android is not the active source, toggle `hdmi_control_enabled` off and
on before another LG discovery scan. If the service reports a hidden-API access error,
diagnose that before changing the device's hidden-API policy.

The service has no boot receiver. To stop it, run
`adb shell am force-stop org.whitecyril.dq03.cecprobe`. The installation
and permission XML can be removed from the overlay after the experiment;
reboot afterward.
