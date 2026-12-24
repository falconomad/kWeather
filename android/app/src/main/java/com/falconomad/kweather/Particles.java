package com.falconomad.kweather;

/** How many stars, raindrops or snowflakes are in the sky. */
final class Particles {
    static final int STARS = 70;
    static final Particles NONE = new Particles(null, 1);
    final int falling;
    final boolean isSnow;
    final float stars, wind;

    /**
     * What is really in the sky while the weather changes. Drops and flakes come and go one after the other, stars fade,
     * and the wind picks up. So nothing appears or jumps from one picture to the next.
     */
    static final class Flow {
        /** The last one is only partly visible while their number changes. */
        double rain, snow, stars, wind;
        private boolean hasStarted;

        boolean isFalling() { return rain > 0 || snow > 0; }
        boolean isEmpty() { return !isFalling() && stars == 0; }

        void step(double dt, Particles goal, boolean calm) {
            double wet = calm || goal.isSnow ? 0 : goal.falling, white = calm || !goal.isSnow ? 0 : goal.falling;
            // The first weather is simply there. Without animations nothing falls at all.
            boolean atOnce = !hasStarted || calm;
            hasStarted = true;
            rain = near(rain, wet, atOnce ? 1 : 1 - Math.exp(-dt * 3.5), 0.2);
            snow = near(snow, white, atOnce ? 1 : 1 - Math.exp(-dt * 3.5), 0.2);
            stars = near(stars, goal.stars, atOnce ? 1 : 1 - Math.exp(-dt * 5), 0.004);
            wind = near(wind, goal.wind, atOnce ? 1 : 1 - Math.exp(-dt * 2), 0.05);
        }

        private static double near(double now, double goal, double share, double within) {
            return share == 1 || Math.abs(goal - now) < within ? goal : now + (goal - now) * share;
        }
    }

    Particles(Forecast.Hour hour, float daylight) {
        isSnow = hour != null && hour.condition == Condition.SNOW;
        falling = hour == null ? 0 : (int) Math.max(0, Math.min(80, hour.precipitation * (isSnow ? 55 : 16)));
        double night = hour == null ? 0 : (1 - daylight) * (1 - hour.cloudCover);
        stars = night > 0.05 ? (float) night : 0;
        wind = hour == null ? 0 : (float) hour.windSpeed;
    }
}
