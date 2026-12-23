package com.falconomad.kweather;

import android.app.job.JobParameters;
import android.app.job.JobService;

/** Brings fresh weather to the widgets, now and then. */
public final class WidgetJob extends JobService {
    @Override public boolean onStartJob(JobParameters p) {
        Widgets.refresh(getApplicationContext(), () -> jobFinished(p, false));
        return true;
    }

    @Override public boolean onStopJob(JobParameters p) { return true; }
}
