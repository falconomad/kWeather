package com.falconomad.kweather;

import org.json.JSONException;
import org.json.JSONObject;

import java.util.Locale;

final class Place {
    /** The name of a place that nobody could name, for example without a connection. */
    static final String UNNAMED = "Current location";

    final String name, detail, id;
    final double latitude, longitude;
    final boolean isCurrent;

    Place(String name, String detail, double latitude, double longitude, boolean isCurrent) {
        this.name = name;
        this.detail = detail;
        this.latitude = latitude;
        this.longitude = longitude;
        this.isCurrent = isCurrent;
        id = isCurrent ? "current" : String.format(Locale.US, "%.2f,%.2f", latitude, longitude);
    }

    /** Within about 3 km. The weather is the same there. */
    boolean isNear(Place other) { return Math.abs(latitude - other.latitude) + Math.abs(longitude - other.longitude) <= 0.03; }

    /** Without a connection a place has no name. If the phone has hardly moved, the name it had is still right. */
    Place namedLike(Place old) {
        return name.equals(UNNAMED) && old != null && isNear(old) ? new Place(old.name, old.detail, latitude, longitude, isCurrent) : this;
    }

    JSONObject json() throws JSONException {
        return new JSONObject().put("name", name).put("detail", detail).put("latitude", latitude).put("longitude", longitude).put("isCurrent", isCurrent);
    }

    static Place from(JSONObject o) throws JSONException {
        return new Place(o.getString("name"), o.optString("detail", ""), o.getDouble("latitude"), o.getDouble("longitude"), o.optBoolean("isCurrent", false));
    }

    @Override public boolean equals(Object other) {
        if (!(other instanceof Place)) return false;
        Place p = (Place) other;
        return p.id.equals(id) && p.name.equals(name) && p.latitude == latitude && p.longitude == longitude;
    }

    @Override public int hashCode() { return id.hashCode(); }
}
