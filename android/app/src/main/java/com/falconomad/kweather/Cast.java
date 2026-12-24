package com.falconomad.kweather;

/** Who can be on stage in a widget. Made by art.py together with the pictures. */
enum Cast {
    SUN(R.layout.cast_sun, R.layout.cast_sun, R.drawable.cast_sun_base, true, 0.1864f, 0.2193f, 0.6364f, 0.5795f),
    SUNHOT(R.layout.cast_sunhot, R.layout.cast_sunhot, R.drawable.cast_sunhot_base, true, 0.1057f, 0.1136f, 0.7773f, 0.7250f),
    SUNCLOUD(R.layout.cast_suncloud, R.layout.cast_suncloud, R.drawable.cast_suncloud_base, true, 0.1420f, 0.1568f, 0.7477f, 0.5420f),
    CLOUD(R.layout.cast_cloud, R.layout.cast_cloud_night, R.drawable.cast_cloud_base, false, 0.1068f, 0.2545f, 0.8261f, 0.3795f),
    RAIN(R.layout.cast_rain, R.layout.cast_rain_night, R.drawable.cast_rain_base, false, 0.1420f, 0.1239f, 0.7523f, 0.5716f),
    DRIZZLE(R.layout.cast_drizzle, R.layout.cast_drizzle_night, R.drawable.cast_drizzle_base, false, 0.1420f, 0.1239f, 0.7523f, 0.5716f),
    STORM(R.layout.cast_storm, R.layout.cast_storm_night, R.drawable.cast_storm_base, false, 0.1432f, 0.1250f, 0.7500f, 0.5727f),
    SNOW(R.layout.cast_snow, R.layout.cast_snow_night, R.drawable.cast_snow_base, false, 0.2261f, 0.1261f, 0.5477f, 0.7432f),
    WIND(R.layout.cast_wind, R.layout.cast_wind_night, R.drawable.cast_wind_base, false, 0.1818f, 0.0955f, 0.6432f, 0.8568f),
    FOG(R.layout.cast_fog, R.layout.cast_fog_night, R.drawable.cast_fog_base, false, 0.0000f, 0.2193f, 0.9330f, 0.6500f),
    MOON(R.layout.cast_moon, R.layout.cast_moon, R.drawable.cast_moon_base, true, 0.2125f, 0.0795f, 0.6602f, 0.7080f),
    MOONCLOUD(R.layout.cast_mooncloud, R.layout.cast_mooncloud, R.drawable.cast_mooncloud_base, true, 0.1170f, 0.0420f, 0.8091f, 0.6659f),
    DROP(R.layout.cast_drop, R.layout.cast_drop, R.drawable.cast_drop_base, false, 0.2705f, 0.2500f, 0.4591f, 0.6057f),
    DRY(R.layout.cast_dry, R.layout.cast_dry, R.drawable.cast_dry_base, false, 0.2705f, 0.2500f, 0.4591f, 0.6057f),
    DIAL(R.layout.cast_dial, R.layout.cast_dial, R.drawable.cast_dial_base, false, 0.1591f, 0.1534f, 0.6852f, 0.6807f);

    /** Layouts with the moving character, for day and night, and one still picture. */
    final int moving, movingAtNight, still;
    /** Lights up the sky around it. */
    final boolean shines;
    /** The part of the square stage it needs. */
    final float x, y, width, height;

    Cast(int moving, int movingAtNight, int still, boolean shines, float x, float y, float width, float height) {
        this.moving = moving;
        this.movingAtNight = movingAtNight;
        this.still = still;
        this.shines = shines;
        this.x = x;
        this.y = y;
        this.width = width;
        this.height = height;
    }

    /** Clouds turn blue at night, like in the app. */
    boolean darkens() { return moving != movingAtNight; }

    static Cast of(Reading r, Metric m) {
        switch (m.form(r)) {
            case SUN: return r.isHot() ? SUNHOT : SUN;
            case SUN_CLOUD: return SUNCLOUD;
            case CLOUD: return CLOUD;
            case RAIN: return r.hour.precipitation > 1.4 ? RAIN : DRIZZLE;
            case STORM: return STORM;
            case SNOWFLAKE: return SNOW;
            case PINWHEEL: return WIND;
            case FOG: return FOG;
            case MOON: return MOON;
            case MOON_CLOUD: return MOONCLOUD;
            case DROP: return r.hour.humidity < 0.35 ? DRY : DROP;
            default: return DIAL;
        }
    }

    static Cast of(Forecast.Day d) {
        switch (d.condition) {
            case CLEAR: return d.high >= 32 ? SUNHOT : SUN;
            case PARTLY: return SUNCLOUD;
            case CLOUDY: return CLOUD;
            case RAIN: return DRIZZLE;
            case STORM: return STORM;
            case SNOW: return SNOW;
            case WIND: return WIND;
            default: return FOG;
        }
    }
}
