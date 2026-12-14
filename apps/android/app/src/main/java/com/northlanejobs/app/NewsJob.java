package com.northlanejobs.app;

import android.app.job.JobParameters;
import android.app.job.JobService;

/** Android runs this about every half hour when alerts are on and the phone is online. */
public class NewsJob extends JobService {
    @Override public boolean onStartJob(JobParameters p) {
        News.WORK.execute(() -> { News.check(getApplicationContext(), false); jobFinished(p, false); });
        return true;
    }

    @Override public boolean onStopJob(JobParameters p) { return false; }
}
