package com.omeda.arc;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Bundle;
import android.util.Base64;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebMessage;
import android.webkit.WebMessagePort;
import android.webkit.WebResourceRequest;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;

public final class IconMatchActivity extends Activity {
    static final String EXTRA_PACKAGE = "com.omeda.arc.icon_match.PACKAGE";
    private static final String HOST = "ashikfaisal123.github.io";
    private static final Uri SITE = Uri.parse("https://" + HOST + "/arc-icon-match/");
    private static final String PNG_URL_PREFIX = "data:image/png;base64,";
    private static final int MAX_PNG_BYTES = 512 * 1024;
    private static final int OPEN_ICON = 1;
    private static final int SAVE_BANNER = 2;

    private WebView web;
    private WebMessagePort bridge;
    private ValueCallback<Uri[]> imagePicker;
    private byte[] pendingDownload;
    private AlertDialog appPicker;
    private String targetPackage;
    private String targetLabel;
    private String iconInput;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        targetPackage = getIntent().getStringExtra(EXTRA_PACKAGE);
        if (targetPackage != null && !loadAppIcon()) {
            Toast.makeText(this, "Could not open this app icon.", Toast.LENGTH_LONG).show();
            finish();
            return;
        }
        web = new WebView(this);
        web.setBackgroundColor(0xff10161e);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setAllowFileAccess(false);
        web.getSettings().setAllowContentAccess(true);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return !isSite(request.getUrl());
            }

            @Override
            public void onPageStarted(WebView view, String url, android.graphics.Bitmap favicon) {
                closeBridge();
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                String currentUrl = view.getUrl();
                if (bridge != null || currentUrl == null || !isSite(Uri.parse(url)) || !isSite(Uri.parse(currentUrl))) return;
                WebMessagePort[] ports = view.createWebMessageChannel();
                bridge = ports[0];
                bridge.setWebMessageCallback(new WebMessagePort.WebMessageCallback() {
                    @Override
                    public void onMessage(WebMessagePort port, WebMessage message) {
                        if (port == bridge) handleMessage(message.getData());
                    }
                });
                String mode = targetPackage == null ? "arc-icon-match:ready" : "arc-icon-match:targeted";
                view.postWebMessage(new WebMessage(mode, new WebMessagePort[]{ports[1]}), SITE);
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (imagePicker != null) imagePicker.onReceiveValue(null);
                imagePicker = callback;
                Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType("image/*");
                if (startPicker(picker, OPEN_ICON)) return true;
                imagePicker = null;
                callback.onReceiveValue(null);
                reply("error", "No image picker is available.");
                return true;
            }
        });
        setContentView(web);
        web.requestFocus();
        web.loadUrl(SITE.toString());
    }

    private boolean isSite(Uri uri) {
        return "https".equals(uri.getScheme()) && HOST.equals(uri.getHost())
                && "/arc-icon-match/".equals(uri.getEncodedPath())
                && (uri.getPort() == -1 || uri.getPort() == 443);
    }

    private boolean loadAppIcon() {
        PackageManager packages = getPackageManager();
        try {
            var app = packages.getApplicationInfo(targetPackage, 0);
            targetLabel = app.loadLabel(packages).toString();
            Drawable drawable = app.loadIcon(packages);
            int width = Math.max(1, drawable.getIntrinsicWidth());
            int height = Math.max(1, drawable.getIntrinsicHeight());
            float scale = 192f / Math.max(width, height);
            int scaledWidth = Math.max(1, Math.round(width * scale));
            int scaledHeight = Math.max(1, Math.round(height * scale));
            Bitmap bitmap = Bitmap.createBitmap(scaledWidth, scaledHeight, Bitmap.Config.ARGB_8888);
            try {
                drawable.setBounds(0, 0, scaledWidth, scaledHeight);
                drawable.draw(new Canvas(bitmap));
                ByteArrayOutputStream png = new ByteArrayOutputStream();
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)) return false;
                iconInput = new JSONObject(Map.of(
                        "name", targetLabel,
                        "image", Base64.encodeToString(png.toByteArray(), Base64.NO_WRAP))).toString();
                return true;
            } finally {
                bitmap.recycle();
            }
        } catch (PackageManager.NameNotFoundException e) {
            return false;
        }
    }

    private void handleMessage(String message) {
        if (message == null || message.length() > MAX_PNG_BYTES * 4 / 3 + 256) return;
        if ("request-icon".equals(message) && iconInput != null) {
            reply("prefill", iconInput);
            return;
        }
        String[] fields = message.split("\\|", 3);
        if (fields.length != 3 || !fields[2].startsWith(PNG_URL_PREFIX)) {
            reply("error", "Arc could not read this banner.");
            return;
        }
        byte[] png;
        try {
            png = Base64.decode(fields[2].substring(PNG_URL_PREFIX.length()), Base64.DEFAULT);
        } catch (IllegalArgumentException error) {
            reply("error", "Arc could not read this banner.");
            return;
        }

        BitmapFactory.Options dimensions = new BitmapFactory.Options();
        dimensions.inJustDecodeBounds = true;
        if (png.length <= MAX_PNG_BYTES) BitmapFactory.decodeByteArray(png, 0, png.length, dimensions);
        if (!"image/png".equals(dimensions.outMimeType) || dimensions.outWidth != 512 || dimensions.outHeight != 288) {
            reply("error", "Choose a 512 × 288 PNG banner.");
            return;
        }

        switch (fields[0]) {
            case "apply" -> {
                if (targetPackage == null) {
                    chooseApp(png);
                } else if (applyBanner(targetPackage, targetLabel, png)) {
                    Toast.makeText(this, "Banner applied to " + targetLabel + ".", Toast.LENGTH_SHORT).show();
                    finish();
                }
            }
            case "save" -> {
                if (pendingDownload != null) return;
                pendingDownload = png;
                String filename = fields[1].matches("[a-z0-9-]{1,130}\\.png") ? fields[1] : "arc-banner.png";
                Intent save = new Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType("image/png")
                        .putExtra(Intent.EXTRA_TITLE, filename);
                if (!startPicker(save, SAVE_BANNER)) {
                    pendingDownload = null;
                    reply("error", "No file saver is available.");
                }
            }
            default -> reply("error", "Arc did not recognize this action.");
        }
    }

    private void chooseApp(byte[] png) {
        if (appPicker != null) return;
        PackageManager packages = getPackageManager();
        Map<String, String> labels = new LinkedHashMap<>();
        for (String category : new String[]{Intent.CATEGORY_LEANBACK_LAUNCHER, Intent.CATEGORY_LAUNCHER}) {
            Intent launch = new Intent(Intent.ACTION_MAIN).addCategory(category);
            for (ResolveInfo app : packages.queryIntentActivities(launch, 0)) {
                labels.putIfAbsent(app.activityInfo.packageName, app.loadLabel(packages).toString());
            }
        }
        ArrayList<Map.Entry<String, String>> apps = new ArrayList<>(labels.entrySet());
        apps.sort(Comparator.comparing(Map.Entry<String, String>::getValue, String.CASE_INSENSITIVE_ORDER)
                .thenComparing(Map.Entry::getKey));
        if (apps.isEmpty()) {
            reply("error", "There are no launchable apps to customize.");
            return;
        }
        String[] choices = apps.stream().map(entry ->
                java.util.Collections.frequency(labels.values(), entry.getValue()) > 1
                        ? entry.getValue() + " (" + entry.getKey() + ")" : entry.getValue()
        ).toArray(String[]::new);
        int[] selection = {-1};
        appPicker = new AlertDialog.Builder(this)
                .setTitle("Apply banner to an app")
                .setSingleChoiceItems(choices, -1, (dialog, index) -> {
                    selection[0] = index;
                    appPicker.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(true);
                })
                .setNegativeButton("Cancel", (dialog, which) -> reply("cancel", ""))
                .setPositiveButton("Apply", (dialog, which) -> {
                    Map.Entry<String, String> app = apps.get(selection[0]);
                    applyBanner(app.getKey(), app.getValue(), png);
                })
                .setOnCancelListener(dialog -> reply("cancel", ""))
                .create();
        appPicker.setOnDismissListener(dialog -> appPicker = null);
        appPicker.show();
        appPicker.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(false);
    }

    private boolean applyBanner(String packageName, String label, byte[] png) {
        File folder = new File(getFilesDir(), "icon-match-banners");
        File banner = null;
        try {
            if (!folder.isDirectory() && !folder.mkdirs()) throw new IOException("Cannot create banner directory");
            banner = File.createTempFile("banner-", ".png", folder);
            try (OutputStream output = new FileOutputStream(banner)) {
                output.write(png);
            }
            // Use the same preference keys as the launcher's Set Custom Banner action.
            SharedPreferences prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE);
            String key = "flutter.custom_banner_" + packageName;
            String oldPath = prefs.getString(key, null);
            if (!prefs.edit().putString(key, banner.getAbsolutePath())
                    .putString("flutter.icon_match_import", UUID.randomUUID().toString()).commit()) {
                prefs.edit().putString(key, oldPath).apply();
                throw new IOException("Cannot save the banner preference");
            }
            if (oldPath != null) {
                File oldBanner = new File(oldPath);
                if (folder.equals(oldBanner.getParentFile())) oldBanner.delete();
            }
            reply("apply", "Banner applied to " + label.replace('|', ' ') + ".");
            return true;
        } catch (IOException error) {
            if (banner != null) banner.delete();
            reply("error", "Arc could not save the banner.");
            return false;
        }
    }

    private boolean startPicker(Intent intent, int code) {
        try {
            startActivityForResult(intent, code);
            return true;
        } catch (android.content.ActivityNotFoundException error) {
            return false;
        }
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        Uri uri = result == RESULT_OK && data != null ? data.getData() : null;
        if (request == OPEN_ICON && imagePicker != null) {
            imagePicker.onReceiveValue(uri != null ? new Uri[]{uri} : null);
            imagePicker = null;
        } else if (request == SAVE_BANNER && pendingDownload != null) {
            if (uri != null) {
                try (OutputStream output = getContentResolver().openOutputStream(uri)) {
                    if (output == null) throw new IOException("Cannot open download");
                    output.write(pendingDownload);
                    reply("save", "PNG saved.");
                } catch (IOException error) {
                    reply("error", "Arc could not save the PNG.");
                }
            }
            pendingDownload = null;
        }
    }

    private void reply(String type, String message) {
        if (bridge != null) bridge.postMessage(new WebMessage(type + "|" + message));
    }

    private void closeBridge() {
        if (bridge != null) {
            bridge.close();
            bridge = null;
        }
    }

    @Override
    protected void onDestroy() {
        if (imagePicker != null) imagePicker.onReceiveValue(null);
        if (appPicker != null) appPicker.dismiss();
        closeBridge();
        if (web != null) web.destroy();
        super.onDestroy();
    }
}
