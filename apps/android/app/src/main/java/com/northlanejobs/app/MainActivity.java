package com.northlanejobs.app;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.NotificationManager;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.HapticFeedbackConstants;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONException;
import org.json.JSONObject;

import java.io.IOException;
import java.io.InputStream;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

/**
 * Northlane for Android: shows the portal that is packed inside the app.
 * The jobs and accounts live on the Northlane server.
 */
public class MainActivity extends Activity {
    // This address is kept by Google for files inside an app. It never goes to the internet.
    static final String HOST = "appassets.androidplatform.net";
    static final String HOME = "https://" + HOST + "/site/portal/index.html";
    static final Map<String, String> TYPES = new HashMap<>();
    static {
        TYPES.put("html", "text/html"); TYPES.put("jpg", "image/jpeg"); TYPES.put("png", "image/png"); TYPES.put("svg", "image/svg+xml");
        TYPES.put("css", "text/css"); TYPES.put("js", "text/javascript"); TYPES.put("webmanifest", "application/manifest+json");
    }

    private FrameLayout box;
    private WebView web;
    private String waiting; // alert key that waits for the answer to the permission question

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        box = new FrameLayout(this);
        box.setBackgroundColor(Color.WHITE);
        box.setOnApplyWindowInsetsListener((v, i) -> {
            if (Build.VERSION.SDK_INT >= 30) {
                Insets s = i.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(s.left, s.top, s.right, s.bottom);
                return WindowInsets.CONSUMED;
            }
            v.setPadding(i.getSystemWindowInsetLeft(), i.getSystemWindowInsetTop(), i.getSystemWindowInsetRight(), i.getSystemWindowInsetBottom());
            return i.consumeSystemWindowInsets();
        });
        setContentView(box);
        if (Build.VERSION.SDK_INT >= 33)
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
        show(b, page(getIntent()));
    }

    private void show(Bundle old, String page) {
        try {
            web = new WebView(this);
        } catch (RuntimeException e) { // no WebView on this phone, or it is being updated
            TextView t = new TextView(this);
            t.setText(R.string.no_view); t.setTextSize(18); t.setPadding(60, 120, 60, 60);
            box.addView(t); web = null; return;
        }
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.setWebViewClient(new Client());
        web.addJavascriptInterface(new Bridge(), "nlAndroid");
        box.addView(web, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        if (old == null || web.restoreState(old) == null) web.loadUrl(HOME + "#" + page);
    }

    private static String page(Intent i) {
        String p = i == null ? null : i.getStringExtra("page");
        return p != null && p.matches("applications|employers|desk") ? p : "jobs";
    }

    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        if (web != null && i.hasExtra("page")) web.loadUrl(HOME + "#" + page(i));
    }

    @Override protected void onSaveInstanceState(Bundle b) { super.onSaveInstanceState(b); if (web != null) web.saveState(b); }

    @Override protected void onResume() {
        super.onResume();
        if (web != null) web.onResume();
        getSystemService(NotificationManager.class).cancelAll();
        tell();
        News.plan(this);
        News.later(this, true);
    }

    @Override protected void onPause() { if (web != null) web.onPause(); super.onPause(); }

    @Override protected void onStop() { News.later(this, true); super.onStop(); }

    @Override protected void onDestroy() { if (web != null) { box.removeAllViews(); web.destroy(); web = null; } super.onDestroy(); }

    // Only for phones before Android 13. Newer ones use the callback in onCreate.
    @SuppressLint("GestureBackNavigation")
    @Override public void onBackPressed() { back(); }

    private void back() {
        if (web == null) { finish(); return; }
        web.evaluateJavascript("!!(window.nlBack&&nlBack())", done -> {
            if ("true".equals(done) || web == null) return;
            if (web.canGoBack()) web.goBack(); else moveTaskToBack(true);
        });
    }

    /** Tells the page whether alerts are on, off or blocked. */
    private void tell() { if (web != null) web.evaluateJavascript("window.nlSet&&nlSet('" + News.state(this) + "')", null); }

    @Override public void onRequestPermissionsResult(int code, String[] names, int[] given) {
        super.onRequestPermissionsResult(code, names, given);
        if (code != 1) return;
        String k = waiting; waiting = null;
        if (k != null && given.length > 0 && given[0] == PackageManager.PERMISSION_GRANTED) News.start(this, k);
        else News.refused(this);
        tell();
    }

    private void ask(JSONObject o) {
        switch (o.optString("k")) {
            case "hello": tell(); break;
            case "tap": web.performHapticFeedback("select".equals(o.optString("s")) ? HapticFeedbackConstants.CLOCK_TICK : HapticFeedbackConstants.VIRTUAL_KEY); break;
            case "copy":
                getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("Northlane", o.optString("text")));
                break;
            case "share": {
                String u = o.optString("url");
                if (!u.startsWith("https://")) return;
                Intent i = new Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_SUBJECT, o.optString("title")).putExtra(Intent.EXTRA_TEXT, o.optString("title") + "\n" + u);
                startActivity(Intent.createChooser(i, getString(R.string.share)));
                break;
            }
            case "settings":
                startActivity(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
                break;
            case "alerts": {
                if (!o.optBoolean("on")) { boolean was = News.key(this) != null; News.stop(this); if (was) tell(); return; }
                String k = o.optString("t");
                if (!k.matches("[0-9a-f]{64}")) return;
                if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                    waiting = k;
                    requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 1);
                } else { News.start(this, k); tell(); }
                break;
            }
            default:
        }
    }

    /** What the page may ask the phone to do. Only the packed page is ever loaded here. */
    private final class Bridge {
        @JavascriptInterface public void post(String json) {
            runOnUiThread(() -> {
                if (web == null || isFinishing() || web.getUrl() == null || !web.getUrl().startsWith("https://" + HOST + "/site/")) return;
                try { ask(new JSONObject(json)); } catch (JSONException ignored) { }
            });
        }
    }

    private final class Client extends WebViewClient {
        @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (!HOST.equals(u.getHost())) return null;
            String p = u.getPath() == null ? "" : u.getPath();
            if (p.startsWith("/site/") && !p.contains("..")) {
                try {
                    InputStream in = getAssets().open(p.substring(1));
                    String type = TYPES.get(p.substring(p.lastIndexOf('.') + 1).toLowerCase(java.util.Locale.ROOT));
                    return new WebResourceResponse(type == null ? "application/octet-stream" : type, "utf-8", 200, "OK", Collections.singletonMap("Cache-Control", "no-cache"), in);
                } catch (IOException ignored) { }
            }
            return new WebResourceResponse("text/plain", "utf-8", 404, "Not found", Collections.emptyMap(), new java.io.ByteArrayInputStream(new byte[0]));
        }

        // Links to other sites open in the browser.
        @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if ("https".equals(u.getScheme()) && HOST.equals(u.getHost())) return false;
            if (r.hasGesture() && ("https".equals(u.getScheme()) || "mailto".equals(u.getScheme()) || "tel".equals(u.getScheme()))) {
                try { startActivity(new Intent("https".equals(u.getScheme()) ? Intent.ACTION_VIEW : "tel".equals(u.getScheme()) ? Intent.ACTION_DIAL : Intent.ACTION_SENDTO, u)); }
                catch (ActivityNotFoundException e) { Toast.makeText(MainActivity.this, R.string.no_app, Toast.LENGTH_SHORT).show(); }
            }
            return true;
        }

        // The phone can stop the page to save memory: show a new one.
        @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
            box.removeAllViews(); v.destroy(); web = null;
            if (!isFinishing()) show(null, "jobs");
            return true;
        }
    }
}
