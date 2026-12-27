package co.edu.konradlorenz.kapp.auth.service;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

import static org.assertj.core.api.Assertions.assertThat;

class RenewalLimitTest {

    private Instant now = Instant.parse("2026-01-01T00:00:00Z");

    private final Clock clock = new Clock() {
        @Override
        public ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return now;
        }
    };

    @Test
    @DisplayName("one session is stopped over its renewals a minute, gets in again after it, and is nobody else's")
    void aWindowPerFamily() {
        RenewalLimit limit = new RenewalLimit(2, clock);
        assertThat(limit.refusedFor("a")).isNull();
        assertThat(limit.refusedFor("a")).isNull();
        now = now.plusSeconds(20);
        assertThat(limit.refusedFor("a")).isEqualTo(Duration.ofSeconds(40));
        assertThat(limit.refusedFor("b")).isNull();
        now = now.plusSeconds(41);
        assertThat(limit.refusedFor("a")).isNull();
    }
}
