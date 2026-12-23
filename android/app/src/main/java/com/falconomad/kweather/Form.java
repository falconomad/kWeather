package com.falconomad.kweather;

/** The shapes the object can take. The order is the scene number in the shader. */
enum Form {
    SUN("Sun"), SUN_CLOUD("Sun and cloud"), CLOUD("Cloud"), RAIN("Rain"), STORM("Storm"), SNOWFLAKE("Snow"), PINWHEEL("Wind"),
    FOG("Fog"), MOON("Moon"), MOON_CLOUD("Moon and cloud"), DROP("Humidity"), DIAL("Pressure");

    final String title;
    Form(String title) { this.title = title; }

    boolean isLight() { return this == SUN || this == SUN_CLOUD || this == MOON || this == MOON_CLOUD; }
}
