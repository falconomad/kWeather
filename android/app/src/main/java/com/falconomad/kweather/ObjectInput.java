package com.falconomad.kweather;

/** What the weather asks of the object. */
final class ObjectInput {
    Form form = Form.SUN;
    Sky sky = Sky.WAITING;
    double windSpeed = 10, cloudCover = 0.5, wetness = 0.5, humidity = 0.6, pressure = 1013, moonPhase = 0.5;
    /** Turns the lake of a folded phone to ice. */
    boolean icy;
    /** Makes the sun angry. */
    boolean isHot;
    /** The person has switched animations off. */
    boolean calm;

    /** The sound that belongs to this character in this mood. */
    String scene() {
        switch (form) {
            case SUN: return isHot ? "hot" : "sun";
            case SUN_CLOUD: return isHot ? "hot" : "suncloud";
            case CLOUD: return "cloud";
            case RAIN: return wetness > 0.6 ? "rain" : "drizzle";
            case STORM: return "storm";
            case SNOWFLAKE: return "snow";
            case PINWHEEL: return "wind";
            case FOG: return "fog";
            case MOON: case MOON_CLOUD: return "moon";
            case DROP: return "drop";
            default: return "dial";
        }
    }
}
