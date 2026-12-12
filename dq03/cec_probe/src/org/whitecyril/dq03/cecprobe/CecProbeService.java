package org.whitecyril.dq03.cecprobe;

import android.app.Service;
import android.content.Intent;
import android.os.IBinder;
import android.util.Log;

import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;

public final class CecProbeService extends Service {
    private static final String TAG = "DQ03CecProbe";
    private Object playbackClient;
    private Object vendorListener;

    @Override
    public void onCreate() {
        super.onCreate();
        try {
            Object manager = getSystemService("hdmi_control");
            if (manager == null) {
                throw new IllegalStateException("HDMI control service is unavailable");
            }
            Method getPlaybackClient = manager.getClass().getMethod("getPlaybackClient");
            playbackClient = getPlaybackClient.invoke(manager);
            if (playbackClient == null) {
                throw new IllegalStateException("Playback CEC client is unavailable");
            }

            Class<?> listenerClass = Class.forName(
                    "android.hardware.hdmi.HdmiControlManager$VendorCommandListener");
            vendorListener = Proxy.newProxyInstance(
                    listenerClass.getClassLoader(),
                    new Class<?>[] {listenerClass},
                    new InvocationHandler() {
                        @Override
                        public Object invoke(Object proxy, Method method, Object[] args) {
                            String name = method.getName();
                            if ("onReceived".equals(name)) {
                                // Android 11: source, destination, payload, hasVendorId.
                                byte[] payload = (byte[]) args[2];
                                Log.i(TAG, "Vendor command src=" + args[0]
                                        + " dst=" + args[1]
                                        + " withVendorId=" + args[3]
                                        + " data=" + hex(payload));
                                if (((Integer) args[0]) == 0
                                        && !((Boolean) args[3])) {
                                    byte[] response = null;
                                    if (payload != null && payload.length == 1
                                            && payload[0] == 0x01) {
                                        response = new byte[] {0x02, 0x05};
                                    } else if (payload != null && payload.length == 2
                                            && payload[0] == 0x04) {
                                        response = new byte[] {0x05, 0x01};
                                    }
                                    if (response != null) {
                                        try {
                                            Method sendVendorCommand = playbackClient.getClass()
                                                    .getMethod("sendVendorCommand", int.class,
                                                            byte[].class, boolean.class);
                                            sendVendorCommand.invoke(playbackClient, 0, response, false);
                                            Log.i(TAG, "Sent LG vendor response dst=0 data="
                                                    + hex(response));
                                        } catch (Throwable e) {
                                            Log.e(TAG, "Could not send LG vendor response", e);
                                        }
                                    }
                                }
                            } else if ("onControlStateChanged".equals(name)) {
                                Log.i(TAG, "CEC enabled=" + args[0] + " reason=" + args[1]);
                            } else if ("toString".equals(name)) {
                                return "DQ03 CEC diagnostic listener";
                            } else if ("hashCode".equals(name)) {
                                return System.identityHashCode(proxy);
                            } else if ("equals".equals(name)) {
                                return proxy == args[0];
                            }
                            return null;
                        }
                    });
            Method setListener = playbackClient.getClass().getMethod(
                    "setVendorCommandListener", listenerClass);
            setListener.invoke(playbackClient, vendorListener);
            Log.i(TAG, "CEC vendor listener registered");
        } catch (Throwable e) {
            Log.e(TAG, "Could not register CEC vendor listener", e);
            stopSelf();
        }
    }

    private static String hex(byte[] data) {
        if (data == null) return "";
        StringBuilder out = new StringBuilder(data.length * 2);
        final char[] digits = "0123456789ABCDEF".toCharArray();
        for (byte value : data) {
            int b = value & 0xff;
            out.append(digits[b >>> 4]).append(digits[b & 15]);
        }
        return out.toString();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && "org.whitecyril.dq03.cecprobe.ACTIVATE".equals(intent.getAction())) {
            try {
                Class<?> callbackClass = Class.forName(
                        "android.hardware.hdmi.HdmiPlaybackClient$OneTouchPlayCallback");
                Object callback = Proxy.newProxyInstance(
                        callbackClass.getClassLoader(),
                        new Class<?>[] {callbackClass},
                        new InvocationHandler() {
                            @Override
                            public Object invoke(Object proxy, Method method, Object[] args) {
                                if ("onComplete".equals(method.getName())) {
                                    Log.i(TAG, "One Touch Play result=" + args[0]);
                                } else if ("toString".equals(method.getName())) {
                                    return "DQ03 CEC One Touch Play callback";
                                } else if ("hashCode".equals(method.getName())) {
                                    return System.identityHashCode(proxy);
                                } else if ("equals".equals(method.getName())) {
                                    return proxy == args[0];
                                }
                                return null;
                            }
                        });
                playbackClient.getClass().getMethod("oneTouchPlay", callbackClass)
                        .invoke(playbackClient, callback);
                Log.i(TAG, "One Touch Play requested");
            } catch (Throwable e) {
                Log.e(TAG, "Could not request One Touch Play", e);
            }
        }
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
