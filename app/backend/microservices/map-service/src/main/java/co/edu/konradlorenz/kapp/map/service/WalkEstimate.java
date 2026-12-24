package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.map.domain.FootprintPart;

import java.util.List;
import java.util.Optional;

/**
 * How far and how long it is on foot between two buildings, from their footprints alone (#300).
 *
 * <p>An estimate, and the contract says so. The two numbers below are the only assumptions it makes, and
 * they live here and nowhere else: the straight line between the nearest corners of the two
 * footprints, times {@link #DETOUR_FACTOR} because nobody walks a straight line across a campus, at
 * {@link #WALKING_SPEED} metres a second. There is no street graph in the data, so nothing better is
 * claimed.
 */
final class WalkEstimate {

    /** What a straight line is multiplied by to stand for the streets between two buildings. */
    static final double DETOUR_FACTOR = 1.3;

    /** A relaxed walk, in metres per second. */
    static final double WALKING_SPEED = 1.2;

    private static final double METRES_PER_DEGREE = 111_195;

    private WalkEstimate() {
    }

    /**
     * @param metres  the estimated distance, rounded to the nearest metre
     * @param minutes the estimated time, rounded up, never less than one
     */
    record Walk(int metres, int minutes) {
    }

    /** Empty when either building has no footprint: nothing is said rather than a guess. */
    static Optional<Walk> between(List<FootprintPart> from, List<FootprintPart> to) {
        double nearest = Double.MAX_VALUE;
        for (FootprintPart a : from) {
            for (List<Double> p : a.ring()) {
                for (FootprintPart b : to) {
                    for (List<Double> q : b.ring()) {
                        nearest = Math.min(nearest, straightLine(p, q));
                    }
                }
            }
        }
        if (nearest == Double.MAX_VALUE) {
            return Optional.empty();
        }
        double metres = nearest * DETOUR_FACTOR;
        int minutes = Math.max(1, (int) Math.ceil(metres / WALKING_SPEED / 60));
        return Optional.of(new Walk((int) Math.round(metres), minutes));
    }

    /** Metres between two {@code [lon, lat]} points, on the plane through them: a campus is small. */
    private static double straightLine(List<Double> p, List<Double> q) {
        double meanLat = Math.toRadians((p.get(1) + q.get(1)) / 2);
        double east = (q.get(0) - p.get(0)) * Math.cos(meanLat) * METRES_PER_DEGREE;
        double north = (q.get(1) - p.get(1)) * METRES_PER_DEGREE;
        return Math.hypot(east, north);
    }
}
