package co.edu.konradlorenz.kapp.gateway.filter;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpStatus;
import org.springframework.mock.http.server.reactive.MockServerHttpRequest;
import org.springframework.mock.web.server.MockServerWebExchange;
import reactor.core.publisher.Mono;

import java.net.InetSocketAddress;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Who the login rate limit counts, including behind a proxy: Spring leaves the address the proxy
 * forwarded unresolved, and reading it as a resolved one answered every login with a 500.
 */
@ExtendWith(OutputCaptureExtension.class)
class AuthRateLimitFilterTest {

    private static RateLimits passwords(int max) {
        return new RateLimits(max, 30, 5, 120, 120, 600, 100);
    }

    private static MockServerHttpRequest login(InetSocketAddress from) {
        return MockServerHttpRequest.post("/auth/login").remoteAddress(from).build();
    }

    @Test
    @DisplayName("an address a proxy forwarded, which Spring leaves unresolved, is counted by its text")
    void forwardedAddress() {
        assertThat(AuthRateLimitFilter.clientKey(login(InetSocketAddress.createUnresolved("100.73.35.53", 0))))
                .isEqualTo("100.73.35.53");
        assertThat(AuthRateLimitFilter.clientKey(login(new InetSocketAddress("127.0.0.1", 50000))))
                .isEqualTo("127.0.0.1");
        assertThat(AuthRateLimitFilter.clientKey(MockServerHttpRequest.post("/auth/login")
                .remoteAddress(new InetSocketAddress("127.0.0.1", 50000))
                .header("X-Forwarded-For", "100.73.35.53").build()))
                .isEqualTo("127.0.0.1");
    }

    @Test
    @DisplayName("behind a proxy the login is let through, then stopped after the attempts allowed")
    void loginsThroughAProxyAreCounted() {
        AuthRateLimitFilter filter = new AuthRateLimitFilter(passwords(2));
        InetSocketAddress phone = InetSocketAddress.createUnresolved("100.73.35.53", 0);
        for (int attempt = 1; attempt <= 3; attempt++) {
            MockServerWebExchange exchange = MockServerWebExchange.from(login(phone));
            filter.filter(exchange, e -> Mono.empty()).block();
            assertThat(exchange.getResponse().getStatusCode())
                    .isEqualTo(attempt <= 2 ? null : HttpStatus.TOO_MANY_REQUESTS);
        }
    }

    @Test
    @DisplayName("replacing a password takes the current one, so it is counted like a login")
    void passwordChangesAreCounted() {
        AuthRateLimitFilter filter = new AuthRateLimitFilter(passwords(1));
        InetSocketAddress phone = new InetSocketAddress("127.0.0.1", 50000);
        HttpStatus last = null;
        for (int attempt = 1; attempt <= 2; attempt++) {
            MockServerWebExchange exchange = MockServerWebExchange.from(
                    MockServerHttpRequest.post("/auth/password").remoteAddress(phone).build());
            filter.filter(exchange, e -> Mono.empty()).block();
            last = (HttpStatus) exchange.getResponse().getStatusCode();
        }
        assertThat(last).isEqualTo(HttpStatus.TOO_MANY_REQUESTS);
    }

    @Test
    @DisplayName("a refused redemption is logged without the pass's code")
    void aRefusedRedemptionWritesNoCode(CapturedOutput output) {
        AuthRateLimitFilter filter = new AuthRateLimitFilter(new RateLimits(10, 1, 5, 120, 120, 600, 100));
        for (int attempt = 1; attempt <= 2; attempt++) {
            filter.filter(MockServerWebExchange.from(MockServerHttpRequest.post("/auth/visitor-passes/MARKED-CODE-7Q/redeem")
                    .remoteAddress(new InetSocketAddress("203.0.113.1", 50000)).build()), e -> Mono.empty()).block();
        }

        assertThat(output.getAll()).contains("/auth/visitor-passes/{code}/redeem").doesNotContain("MARKED-CODE");
    }

    @Test
    @DisplayName("a caller whose window ended is forgotten, not kept for as long as the gateway runs")
    void endedWindowsAreForgotten() {
        AtomicReference<Instant> now = new AtomicReference<>(Instant.parse("2026-01-01T00:00:00Z"));
        Clock clock = new Clock() {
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
                return now.get();
            }
        };
        AuthRateLimitFilter filter = new AuthRateLimitFilter(passwords(10), clock);
        for (int caller = 1; caller <= 50; caller++) {
            attempt(filter, "10.0.0." + caller);
        }
        assertThat(filter.counted()).isEqualTo(50);
        now.set(now.get().plusSeconds(61));
        attempt(filter, "10.0.1.1");
        assertThat(filter.counted()).isEqualTo(1);
    }

    private static void attempt(AuthRateLimitFilter filter, String from) {
        filter.filter(MockServerWebExchange.from(login(new InetSocketAddress(from, 50000))), e -> Mono.empty()).block();
    }
}
