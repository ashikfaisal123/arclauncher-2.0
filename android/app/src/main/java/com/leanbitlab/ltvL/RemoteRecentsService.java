package com.omeda.arc;

import android.accessibilityservice.AccessibilityService;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;

/** Handles only the Lenovo remote's physical menu key. */
public final class RemoteRecentsService extends AccessibilityService {
    private static final int REMOTE_VENDOR = 0x2420;
    private static final int REMOTE_PRODUCT = 0x0130;
    private static final int MENU_SCAN_CODE = 127;
    private static final int CONSUMER_MENU_SCAN_CODE = 139;
    private static final long DOUBLE_PRESS_MS = 350;
    private static final long HOLD_MS = 550;
    private static final long RECENTS_SWITCH_MS = 250;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private boolean pressed;
    private boolean held;
    private boolean waitingForSecondPress;
    private boolean secondPress;

    private final Runnable singlePress = () -> {
        waitingForSecondPress = false;
        // Keep the remote's original Menu action on the rooted build.
        try {
            new ProcessBuilder("su", "-c", "input keyevent KEYCODE_MENU")
                    .redirectErrorStream(true).start();
        } catch (java.io.IOException unavailable) {
            android.util.Log.w("ArcRemote", "Could not forward the original Menu key", unavailable);
        }
    };
    private final Runnable longPress = () -> {
        if (!pressed) return;
        held = true;
        try {
            startActivity(new Intent(this, ArcTaskSwitcherActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS));
        } catch (RuntimeException unavailable) {
            performGlobalAction(GLOBAL_ACTION_RECENTS);
        }
    };
    private final Runnable switchRecent = () -> performGlobalAction(GLOBAL_ACTION_RECENTS);

    @Override protected boolean onKeyEvent(KeyEvent event) {
        var device = event.getDevice();
        int scanCode = event.getScanCode();
        if (event.getKeyCode() != KeyEvent.KEYCODE_MENU ||
                (scanCode != MENU_SCAN_CODE && scanCode != CONSUMER_MENU_SCAN_CODE)
                || device == null || device.getVendorId() != REMOTE_VENDOR
                || device.getProductId() != REMOTE_PRODUCT) {
            return false;
        }
        if (event.getAction() == KeyEvent.ACTION_DOWN) {
            if (pressed || event.getRepeatCount() != 0) return true;
            pressed = true;
            held = false;
            secondPress = waitingForSecondPress;
            waitingForSecondPress = false;
            handler.removeCallbacks(singlePress);
            handler.postDelayed(longPress, HOLD_MS);
            return true;
        }
        if (event.getAction() != KeyEvent.ACTION_UP || !pressed) return true;
        pressed = false;
        handler.removeCallbacks(longPress);
        if (held || event.isCanceled()) return true;
        if (secondPress) {
            if (performGlobalAction(GLOBAL_ACTION_RECENTS)) {
                handler.removeCallbacks(switchRecent);
                handler.postDelayed(switchRecent, RECENTS_SWITCH_MS);
            }
        } else {
            waitingForSecondPress = true;
            handler.postDelayed(singlePress, DOUBLE_PRESS_MS);
        }
        return true;
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent event) {}

    @Override public void onInterrupt() {
        handler.removeCallbacksAndMessages(null);
        pressed = held = waitingForSecondPress = secondPress = false;
    }

    @Override public void onDestroy() {
        onInterrupt();
        super.onDestroy();
    }
}
