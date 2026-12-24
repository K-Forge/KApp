package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.map.domain.FootprintPart;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class WalkEstimateTest {

    private static FootprintPart part(double lon, double lat) {
        return new FootprintPart(null, 1, null, 0, null, List.of(List.of(lon, lat), List.of(lon, lat + 0.0001)));
    }

    @Test
    void nothingWithoutAFootprint() {
        assertThat(WalkEstimate.between(List.of(), List.of(part(-74.06, 4.65)))).isEmpty();
    }

    @Test
    void straightLineTimesTheDetourAtWalkingSpeed() {
        // The nearest corners are 0.0009 degrees of latitude apart, about 100 m; times 1.3 is 130 m; at 1.2 m/s, 2 minutes.
        var walk = WalkEstimate.between(List.of(part(-74.06, 4.65)), List.of(part(-74.06, 4.651))).orElseThrow();
        assertThat(walk.metres()).isBetween(128, 132);
        assertThat(walk.minutes()).isEqualTo(2);
    }

    @Test
    void usesTheNearestCornersNotTheCentres() {
        var near = WalkEstimate.between(List.of(part(-74.06, 4.65)), List.of(part(-74.06, 4.6501))).orElseThrow();
        assertThat(near.metres()).isLessThan(15);
        assertThat(near.minutes()).isEqualTo(1);
    }
}
