package com.northlanejobs.app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Alerts. The app keeps a key that can only ask the server
 * "when was the newest answer, applicant or job to approve?". It cannot read names or messages.
 */
final class News {
    private static final String API = "https://xrstsspzhcfptkxgbxgo.supabase.co/rest/v1/rpc/ring", PUBLIC_KEY = "sb_publishable_Cc3rJAiDxasclUUWDEYfmg__NrK954X";
    private static final int JOB = 7;
    private static final String CHANNEL = "news";
    private static final String[] KINDS = {"answer", "applicant", "review"}, PAGES = {"applications", "employers", "desk"};
    private static final int[] TEXTS = {R.string.answer, R.string.applicant, R.string.review};
    static final ExecutorService WORK = Executors.newSingleThreadExecutor();

    private News() { }

    private static SharedPreferences store(Context c) { return c.getApplicationContext().getSharedPreferences("news", Context.MODE_PRIVATE); }

    static String key(Context c) { return store(c).getString("key", null); }

    private static boolean allowed(Context c) {
        NotificationManager m = c.getSystemService(NotificationManager.class);
        NotificationChannel h = m.getNotificationChannel(CHANNEL);
        return m.areNotificationsEnabled() && (h == null || h.getImportance() != NotificationManager.IMPORTANCE_NONE);
    }

    static String state(Context c) {
        boolean on = key(c) != null;
        if (allowed(c)) return on ? "on" : "off";
        // Android 13 and later start as "not allowed": that is only "blocked" after the person said no.
        return on || android.os.Build.VERSION.SDK_INT < 33 || store(c).getBoolean("refused", false) ? "blocked" : "off";
    }

    static void refused(Context c) { store(c).edit().putBoolean("refused", true).apply(); }

    static void start(Context c, String key) {
        store(c).edit().clear().putString("key", key).apply();
        c.getSystemService(NotificationManager.class).createNotificationChannel(new NotificationChannel(CHANNEL, c.getString(R.string.channel), NotificationManager.IMPORTANCE_DEFAULT));
        later(c, true);
        plan(c);
    }

    /** A force stop removes the job, so it is put back when the app is opened. */
    static void plan(Context c) {
        JobScheduler s = c.getSystemService(JobScheduler.class);
        if (key(c) != null && s.getPendingJob(JOB) == null) s.schedule(new JobInfo.Builder(JOB, new ComponentName(c, NewsJob.class))
                .setPeriodic(30 * 60 * 1000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build());
    }

    static void stop(Context c) {
        store(c).edit().clear().apply();
        c.getSystemService(JobScheduler.class).cancel(JOB);
        c.getSystemService(NotificationManager.class).cancelAll();
    }

    /** Quietly: the person is looking at the app, so nothing needs a notice. */
    static void later(Context c, boolean quietly) {
        Context a = c.getApplicationContext();
        if (key(a) != null) WORK.execute(() -> check(a, quietly));
    }

    static void check(Context c, boolean quietly) {
        String key = key(c);
        if (key == null) return;
        String r = ring(key);
        if (r == null || !key.equals(key(c))) return;
        if (r.trim().equals("null")) { stop(c); return; } // the server no longer knows the key
        JSONObject o;
        try { o = new JSONObject(r); } catch (JSONException e) { return; }
        SharedPreferences s = store(c);
        SharedPreferences.Editor e = s.edit();
        for (int i = 0; i < KINDS.length; i++) {
            long now = o.optLong(KINDS[i]), seen = s.getLong(KINDS[i], 0);
            if (now <= seen) continue;
            e.putLong(KINDS[i], now);
            if (!quietly && allowed(c)) notice(c, i);
        }
        e.apply();
    }

    private static void notice(Context c, int i) {
        Intent open = new Intent(c, MainActivity.class).putExtra("page", PAGES[i]).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent p = PendingIntent.getActivity(c, i, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        c.getSystemService(NotificationManager.class).notify(i + 1, new Notification.Builder(c, CHANNEL).setSmallIcon(R.drawable.ic_news).setColor(c.getColor(R.color.deep))
                .setContentTitle(c.getString(R.string.app_name)).setContentText(c.getString(TEXTS[i])).setContentIntent(p).setAutoCancel(true).build());
    }

    private static String ring(String key) {
        HttpURLConnection h = null;
        try {
            h = (HttpURLConnection) new URL(API).openConnection();
            h.setConnectTimeout(15000); h.setReadTimeout(15000); h.setDoOutput(true); h.setRequestMethod("POST");
            h.setRequestProperty("apikey", PUBLIC_KEY); h.setRequestProperty("Content-Type", "application/json");
            try (OutputStream o = h.getOutputStream()) { o.write(("{\"t\":\"" + key + "\"}").getBytes(StandardCharsets.UTF_8)); }
            if (h.getResponseCode() != 200) return null;
            try (InputStream in = h.getInputStream()) {
                ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] d = new byte[2048]; int n;
                while ((n = in.read(d)) > 0 && b.size() < 20000) b.write(d, 0, n);
                return b.toString("UTF-8");
            }
        } catch (IOException e) {
            return null;
        } finally {
            if (h != null) h.disconnect();
        }
    }
}
