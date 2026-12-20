package com.omeda.arc;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.res.Resources;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorMatrix;
import android.graphics.ColorMatrixColorFilter;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;
import android.os.Build;
import android.text.TextPaint;
import android.text.TextUtils;
import android.util.Xml;

import org.xmlpull.v1.XmlPullParser;
import org.xmlpull.v1.XmlPullParserException;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;

final class ThemedAppBanner {
    private static final String PACK = "com.donnnno.arcticons";
    private final Context context;
    private final PackageManager packages;
    private Map<String, String> components = new HashMap<>();
    private Map<String, String> packageIcons = new HashMap<>();
    private long packVersion = -1;

    ThemedAppBanner(Context context) {
        this.context = context;
        packages = context.getPackageManager();
    }

    byte[] render(String packageName) throws PackageManager.NameNotFoundException {
        ApplicationInfo app = packages.getApplicationInfo(packageName, 0);
        Bitmap banner = Bitmap.createBitmap(512, 288, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(banner);
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(Color.rgb(29, 40, 52));
        canvas.drawRoundRect(new RectF(2, 2, 510, 286), 26, 26, paint);
        paint.setColor(Color.rgb(76, 86, 101));
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(2);
        canvas.drawRoundRect(new RectF(2, 2, 510, 286), 26, 26, paint);

        drawGlyph(app, canvas, 256, 114, 128, 112);

        TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        labelPaint.setColor(Color.rgb(217, 223, 230));
        labelPaint.setTextAlign(Paint.Align.CENTER);
        labelPaint.setTextSize(27);
        CharSequence label = TextUtils.ellipsize(app.loadLabel(packages), labelPaint, 454, TextUtils.TruncateAt.END);
        canvas.drawText(label.toString(), 256, 237, labelPaint);

        return encodePng(banner);
    }

    byte[] renderGlyph(String packageName) throws PackageManager.NameNotFoundException {
        ApplicationInfo app = packages.getApplicationInfo(packageName, 0);
        Bitmap icon = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888);
        drawGlyph(app, new Canvas(icon), 96, 96, 180, 144);
        return encodePng(icon);
    }

    private static byte[] encodePng(Bitmap bitmap) {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, output);
        bitmap.recycle();
        return output.toByteArray();
    }

    private void drawGlyph(ApplicationInfo app, Canvas canvas, int centerX, int centerY,
                           int flatSize, int legacySize) {
        Drawable glyph = fromPack(app.packageName);
        boolean flat = glyph != null;
        if (!flat) {
            glyph = app.loadIcon(packages);
            if (Build.VERSION.SDK_INT >= 33 && glyph instanceof AdaptiveIconDrawable adaptive) {
                Drawable monochrome = adaptive.getMonochrome();
                if (monochrome != null) {
                    glyph = monochrome;
                    flat = true;
                }
            }
        }

        glyph = glyph.mutate();
        if (flat) {
            glyph.setTint(Color.WHITE);
        } else {
            ColorMatrix gray = new ColorMatrix();
            gray.setSaturation(0);
            glyph.setColorFilter(new ColorMatrixColorFilter(gray));
        }
        int size = flat ? flatSize : legacySize;
        int width = size, height = size;
        if (glyph.getIntrinsicWidth() > 0 && glyph.getIntrinsicHeight() > 0) {
            float scale = (float) size / Math.max(glyph.getIntrinsicWidth(), glyph.getIntrinsicHeight());
            width = Math.max(1, Math.round(scale * glyph.getIntrinsicWidth()));
            height = Math.max(1, Math.round(scale * glyph.getIntrinsicHeight()));
        }
        glyph.setBounds(centerX - width / 2, centerY - height / 2,
                centerX + (width + 1) / 2, centerY + (height + 1) / 2);
        glyph.draw(canvas);
    }

    private synchronized Drawable fromPack(String packageName) {
        try {
            long version = packages.getPackageInfo(PACK, 0).lastUpdateTime;
            Context pack = context.createPackageContext(PACK, 0);
            if (version != packVersion) {
                readPack(pack);
                packVersion = version;
            }
            Intent launch = packages.getLeanbackLaunchIntentForPackage(packageName);
            if (launch == null) launch = packages.getLaunchIntentForPackage(packageName);
            ComponentName component = launch == null ? null : launch.getComponent();
            String icon = component == null ? null : components.get(component.flattenToString());
            if (icon == null) icon = packageIcons.get(packageName);
            if (icon == null) return null;
            Resources resources = pack.getResources();
            int id = resources.getIdentifier(icon, "drawable", PACK);
            return id == 0 ? null : resources.getDrawable(id, pack.getTheme());
        } catch (PackageManager.NameNotFoundException | IOException | XmlPullParserException |
                 Resources.NotFoundException ignored) {
            return null;
        }
    }

    private void readPack(Context pack) throws IOException, XmlPullParserException {
        Map<String, String> byComponent = new HashMap<>();
        Map<String, String> byPackage = new HashMap<>();
        try (InputStream stream = pack.getAssets().open("appfilter.xml")) {
            XmlPullParser parser = Xml.newPullParser();
            parser.setInput(stream, null);
            while (parser.next() != XmlPullParser.END_DOCUMENT) {
                if (parser.getEventType() != XmlPullParser.START_TAG || !"item".equals(parser.getName())) continue;
                String key = parser.getAttributeValue(null, "component");
                String icon = parser.getAttributeValue(null, "drawable");
                if (key == null || icon == null || !key.startsWith("ComponentInfo{") || !key.endsWith("}")) continue;
                ComponentName component = ComponentName.unflattenFromString(key.substring(14, key.length() - 1));
                if (component == null) continue;
                byComponent.putIfAbsent(component.flattenToString(), icon);
                byPackage.putIfAbsent(component.getPackageName(), icon);
            }
        }
        components = byComponent;
        packageIcons = byPackage;
    }
}
