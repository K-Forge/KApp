package co.edu.konradlorenz.kapp.gateway.filter;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.mock.http.server.reactive.MockServerHttpRequest;
import org.springframework.mock.web.server.MockServerWebExchange;
import reactor.core.publisher.Mono;
import reactor.core.publisher.Sinks;

import java.net.InetSocketAddress;
import java.net.URI;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

import static org.assertj.core.api.Assertions.assertThat;

class RateLimitByEndpointTest {

    /** passwords 10, visitor 2 an address, 3 a code, 4 in all, Microsoft 3, renewals 4, two at once. */
    private static final RateLimits SMALL = new RateLimits(10, 2, 3, 4, 3, 4, 2);

    private final Time time = new Time();
    private final AuthRateLimitFilter filter = new AuthRateLimitFilter(SMALL, time);

    private MockServerWebExchange post(String path, String from) {
        MockServerWebExchange exchange = MockServerWebExchange.from(MockServerHttpRequest
                .method(org.springframework.http.HttpMethod.POST, URI.create(path))
                .remoteAddress(new InetSocketAddress(from, 50000)).build());
        filter.filter(exchange, e -> Mono.empty()).block();
        return exchange;
    }

    private boolean refused(String path, String from) {
        return post(path, from).getResponse().getStatusCode() == HttpStatus.TOO_MANY_REQUESTS;
    }

    @Test
    @DisplayName("each endpoint has its own limit per address, which ends with the window and is nobody else's")
    void perAddress() {
        for (int i = 1; i <= 3; i++) {
            assertThat(refused("/auth/microsoft", "203.0.113.1")).isFalse();
        }
        time.pass(20);
        MockServerWebExchange over = post("/auth/microsoft", "203.0.113.1");
        assertThat(over.getResponse().getStatusCode()).isEqualTo(HttpStatus.TOO_MANY_REQUESTS);
        assertThat(over.getResponse().getHeaders().getFirst("Retry-After")).isEqualTo("40");
        assertThat(refused("/auth/microsoft", "203.0.113.2")).isFalse();
        for (int i = 1; i <= 4; i++) {
            assertThat(refused("/auth/refresh", "203.0.113.1")).isFalse();
        }
        assertThat(refused("/auth/refresh", "203.0.113.1")).isTrue();
        time.pass(41);
        assertThat(refused("/auth/microsoft", "203.0.113.1")).isFalse();
    }

    @Test
    @DisplayName("a pass is limited by address, by code and in all, and a refused caller spends none of the total")
    void visitorPasses() {
        assertThat(refused("/auth/visitor-passes/AAAA/redeem", "203.0.113.1")).isFalse();
        assertThat(refused("/auth/visitor-passes/BBBB/redeem", "203.0.113.1")).isFalse();
        for (int i = 0; i < 20; i++) {
            assertThat(refused("/auth/visitor-passes/CCCC/redeem", "203.0.113.1")).isTrue();
        }
        assertThat(refused("/auth/visitor-passes/AAAA/redeem", "203.0.113.2")).isFalse();
        assertThat(refused("/auth/visitor-passes/AAAA/redeem", "203.0.113.3")).isFalse();
        assertThat(refused("/auth/visitor-passes/AAAA/redeem", "203.0.113.4")).as("the code").isTrue();
        assertThat(refused("/auth/visitor-passes/DDDD/redeem", "203.0.113.5")).as("the total").isTrue();
        time.pass(61);
        assertThat(refused("/auth/visitor-passes/AAAA/redeem", "203.0.113.4")).isFalse();
    }

    @Test
    @DisplayName("there is no total a minute for signing in: many addresses do not use up anybody else's")
    void noTotalForSigningIn() {
        for (int caller = 1; caller <= 200; caller++) {
            assertThat(refused("/auth/microsoft", "10.0.0." + caller)).isFalse();
        }
    }

    @Test
    @DisplayName("a caller with no address of its own is not held to a shared one, except for passwords")
    void unnamedCallers() {
        for (int i = 0; i < 20; i++) {
            assertThat(refused("/auth/microsoft", "127.0.0.1")).isFalse();
            assertThat(refused("/auth/refresh", "::1")).isFalse();
        }
        for (int i = 0; i < 10; i++) {
            assertThat(refused("/auth/login", "127.0.0.1")).isFalse();
        }
        assertThat(refused("/auth/login", "127.0.0.1")).isTrue();
    }

    @Test
    @DisplayName("an IPv6 caller is counted by its /64")
    void ipv6ByNetwork() {
        for (int i = 1; i <= 3; i++) {
            assertThat(refused("/auth/microsoft", "2001:db8:1:1::" + i)).isFalse();
        }
        assertThat(refused("/auth/microsoft", "2001:db8:1:1:ffff::9")).isTrue();
        assertThat(refused("/auth/microsoft", "2001:db8:1:2::1")).isFalse();
    }

    @Test
    @DisplayName("a path written another way is counted like the one it reaches")
    void encodedPaths() {
        assertThat(refused("/auth/microsoft", "203.0.113.1")).isFalse();
        assertThat(refused("/auth/%6Dicrosoft", "203.0.113.1")).isFalse();
        assertThat(refused("/auth/microsoft;a=b", "203.0.113.1")).isFalse();
        assertThat(refused("/%61uth/microsoft", "203.0.113.1")).isTrue();
    }

    @Test
    @DisplayName("only so many are in flight at once, and each one answered makes room")
    void concurrent() {
        Sinks.Empty<Void> slow = Sinks.empty();
        for (int i = 1; i <= 2; i++) {
            filter.filter(MockServerWebExchange.from(MockServerHttpRequest.post("/auth/refresh")
                    .remoteAddress(new InetSocketAddress("203.0.113." + i, 1)).build()), e -> slow.asMono())
                    .subscribe();
        }
        assertThat(refused("/auth/refresh", "203.0.113.9")).isTrue();
        slow.tryEmitEmpty();
        assertThat(refused("/auth/refresh", "203.0.113.9")).isFalse();
    }

    private static final class Time extends Clock {
        private Instant now = Instant.parse("2026-01-01T00:00:00Z");

        void pass(int seconds) {
            now = now.plus(Duration.ofSeconds(seconds));
        }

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
    }
}
