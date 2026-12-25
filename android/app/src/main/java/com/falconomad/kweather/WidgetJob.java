package com.falconomad.kweather;

import android.app.job.JobParameters;
import android.app.job.JobService;

/** Brings fresh weather to the widgets, now and then. */
public final class WidgetJob extends JobService {
    @Override public boolean onStartJob(JobParameters p) {
        Runnable done = () -> jobFinished(p, false);
        if (p.getJobId() == Widgets.REDRAW) Widgets.redraw(getApplicationContext(), done); else Widgets.refresh(getApplicationContext(), done);
        return true;
    }

    @Override public boolean onStopJob(JobParameters p) { return true; }
}
