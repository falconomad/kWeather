package com.falconomad.kweather;

/** The weather in one word. Every source maps its own codes to these. */
enum Condition {
    CLEAR, PARTLY, CLOUDY, RAIN, STORM, SNOW, WIND, FOG;

    String title(boolean isDay) {
        switch (this) {
            case CLEAR: return isDay ? "Clear" : "Clear night";
            case PARTLY: return "Partly cloudy";
            case CLOUDY: return "Cloudy";
            case RAIN: return "Rain";
            case STORM: return "Thunderstorm";
            case SNOW: return "Snow";
            case WIND: return "Windy";
            default: return "Fog";
        }
    }

    Form form(boolean isDay) {
        switch (this) {
            case CLEAR: return isDay ? Form.SUN : Form.MOON;
            case PARTLY: return isDay ? Form.SUN_CLOUD : Form.MOON_CLOUD;
            case CLOUDY: return Form.CLOUD;
            case RAIN: return Form.RAIN;
            case STORM: return Form.STORM;
            case SNOW: return Form.SNOWFLAKE;
            case WIND: return Form.PINWHEEL;
            default: return Form.FOG;
        }
    }
}
