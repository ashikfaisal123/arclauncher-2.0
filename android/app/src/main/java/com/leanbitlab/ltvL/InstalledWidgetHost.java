
package com.omeda.arc;

import android.app.Activity;
import android.appwidget.AppWidgetHost;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProviderInfo;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.view.View;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

final class InstalledWidgetHost extends PlatformViewFactory implements EventChannel.StreamHandler {
    private static final int HOST_ID=2803;
    private static final int BIND=4810, CONFIGURE=4811;
    private final Activity activity;
    private final AppWidgetManager manager;
    private final AppWidgetHost host;
    private MethodChannel.Result pending;
    private int pendingId=AppWidgetManager.INVALID_APPWIDGET_ID;
    private boolean listening;
    private EventChannel.EventSink providerEvents;
    private List<Map<String,Object>> lastProviders;

    InstalledWidgetHost(Activity activity) {
        super(StandardMessageCodec.INSTANCE);
        this.activity=activity;
        manager=AppWidgetManager.getInstance(activity);
        host=new AppWidgetHost(activity,HOST_ID) {
            @Override protected void onProvidersChanged() {
                refreshProviders();
            }
        };
    }

    void start() {
        if (listening) return;
        try {
            host.startListening();
            listening=true;
            refreshProviders();
        } catch (RuntimeException failure) {
            android.util.Log.w("ArcWidgets","Widget listener unavailable",failure);
        }
    }

    void stop() {
        if (!listening) return;
        host.stopListening();
        listening=false;
    }

    void close() {
        if (pending != null) cancel(null);
        providerEvents = null;
        stop();
    }

    @Override public void onListen(Object arguments, EventChannel.EventSink events) {
        providerEvents = events;
        lastProviders = null;
        refreshProviders();
    }

    @Override public void onCancel(Object arguments) {
        providerEvents = null;
    }

    void refreshProviders() {
        var current = providers();
        if (current.equals(lastProviders)) return;
        lastProviders = current;
        if (providerEvents != null) providerEvents.success(current);
    }

    List<Map<String,Object>> providers() {
        var choices=new ArrayList<Map<String,Object>>();
        for(var info:manager.getInstalledProviders()) {
            if((info.widgetCategory & AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN)==0) continue;
            var item=describe(info);
            item.put("provider",info.provider.flattenToString());
            choices.add(item);
        }
        choices.sort(java.util.Comparator.<Map<String,Object>, String>comparing(
                item -> item.get("app").toString(), String.CASE_INSENSITIVE_ORDER)
                .thenComparing(item -> item.get("label").toString(), String.CASE_INSENSITIVE_ORDER)
                .thenComparing(item -> item.get("provider").toString()));
        return choices;
    }

    private Map<String,Object> describe(AppWidgetProviderInfo info) {
        var result=new HashMap<String,Object>();
        var packages=activity.getPackageManager();
        result.put("label",info.loadLabel(packages));
        try {
            var app=packages.getApplicationInfo(info.provider.getPackageName(),0);
            result.put("app",packages.getApplicationLabel(app).toString());
        } catch (android.content.pm.PackageManager.NameNotFoundException missing) {
            result.put("app",info.provider.getPackageName());
        }
        float density=activity.getResources().getDisplayMetrics().density;
        result.put("width",(int)Math.ceil(info.minWidth/density));
        result.put("height",(int)Math.ceil(info.minHeight/density));
        return result;
    }

    void add(String name, MethodChannel.Result callback) {
        if (pending!=null) {
            callback.error("binding_busy","Finish adding the previous widget first",null);
            return;
        }
        var provider=ComponentName.unflattenFromString(name);
        if(provider==null || manager.getInstalledProviders().stream().noneMatch(info->info.provider.equals(provider))) {
            callback.error("provider_missing","This widget is no longer installed",null);
            return;
        }
        pending=callback;
        try {
            pendingId=host.allocateAppWidgetId();
            if(manager.bindAppWidgetIdIfAllowed(pendingId,provider)) {
                configureOrFinish();
            } else {
                var request=new Intent(AppWidgetManager.ACTION_APPWIDGET_BIND)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,pendingId)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER,provider);
                activity.startActivityForResult(request,BIND);
            }
        } catch(RuntimeException error) {
            cancel("Android could not authorize this widget");
        }
    }

    boolean onActivityResult(int request,int result) {
        if(request!=BIND && request!=CONFIGURE) return false;
        if(pending==null) return true;
        if(result!=Activity.RESULT_OK) cancel(null);
        else if(request==BIND) configureOrFinish();
        else finish();
        return true;
    }

    private void configureOrFinish() {
        var info=manager.getAppWidgetInfo(pendingId);
        if(info==null) {
            cancel("Android did not bind the widget");
            return;
        }
        boolean optional=Build.VERSION.SDK_INT>=31 &&
            (info.widgetFeatures & AppWidgetProviderInfo.WIDGET_FEATURE_CONFIGURATION_OPTIONAL)!=0;
        if(info.configure==null || optional) {
            finish();
            return;
        }
        try {
            host.startAppWidgetConfigureActivityForResult(activity,pendingId,0,CONFIGURE,null);
        } catch(RuntimeException error) {
            cancel("Could not open this widget's setup");
        }
    }

    private void finish() {
        var info=manager.getAppWidgetInfo(pendingId);
        if(info==null) {
            cancel("Widget is no longer available");
            return;
        }
        var added=describe(info);
        added.put("id",pendingId);
        var callback=pending;
        pending=null;
        pendingId=AppWidgetManager.INVALID_APPWIDGET_ID;
        callback.success(added);
    }

    private void cancel(String error) {
        var callback=pending;
        pending=null;
        if(pendingId!=AppWidgetManager.INVALID_APPWIDGET_ID) host.deleteAppWidgetId(pendingId);
        pendingId=AppWidgetManager.INVALID_APPWIDGET_ID;
        if(error==null) callback.success(null);
        else callback.error("widget_setup",error,null);
    }

    void remove(int id) {
        host.deleteAppWidgetId(id);
    }

    @Override public PlatformView create(Context context,int viewId,Object args) {
        int id=((Number)args).intValue();
        var info=manager.getAppWidgetInfo(id);
        if(info==null) {
            var missing=new TextView(context);
            missing.setText("Widget unavailable");
            return new PlatformView() {
                @Override public View getView() {return missing;}
                @Override public void dispose(){}
            };
        }
        var view=host.createView(context,id,info);
        view.setFocusable(false);
        view.addOnLayoutChangeListener((v,left,top,right,bottom,oldLeft,oldTop,oldRight,oldBottom)->{
            if(right-left==oldRight-oldLeft && bottom-top==oldBottom-oldTop) return;
            float density=context.getResources().getDisplayMetrics().density;
            int width=Math.max(1,Math.round((right-left)/density));
            int height=Math.max(1,Math.round((bottom-top)/density));
            view.updateAppWidgetSize(null,width,height,width,height);
        });
        return new PlatformView() {
            @Override public View getView() {return view;}
            @Override public void dispose(){}
        };
    }
}

