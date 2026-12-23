package com.falconomad.kweather;

/** How many stars, raindrops or snowflakes are in the sky. */
final class Particles {
    static final int STARS = 70;
    static final Particles NONE = new Particles(null, 1);
    final int falling;
    final boolean isSnow;
    final float stars, wind;

    Particles(Forecast.Hour hour, float daylight) {
        isSnow = hour != null && hour.condition == Condition.SNOW;
        falling = hour == null ? 0 : (int) Math.max(0, Math.min(80, hour.precipitation * (isSnow ? 55 : 16)));
        double night = hour == null ? 0 : (1 - daylight) * (1 - hour.cloudCover);
        stars = night > 0.05 ? (float) night : 0;
        wind = hour == null ? 0 : (float) hour.windSpeed;
    }
}
