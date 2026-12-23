package com.falconomad.kweather;

final class Moon {
    private static final double CYCLE = 29.530588;
    private static final String[] NAMES = {"New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"};

    private Moon() {}

    /** 0 is new moon, 0.5 is full moon. */
    static double phase(double date) {
        double knownNewMoon = 947_182_440.0; // 6 January 2000, 18:14 UTC
        double age = ((date - knownNewMoon) / 86_400) % CYCLE;
        return (age < 0 ? age + CYCLE : age) / CYCLE;
    }

    static double illumination(double phase) { return (1 - Math.cos(phase * 2 * Math.PI)) / 2; }
    static String name(double phase) { return NAMES[(int) Math.round(phase * 8) % 8]; }
}
