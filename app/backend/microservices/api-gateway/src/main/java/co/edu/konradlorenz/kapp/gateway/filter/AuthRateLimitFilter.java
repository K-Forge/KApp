package co.edu.konradlorenz.kapp.gateway.filter;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.server.reactive.ServerHttpRequest;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ServerWebExchange;
import org.springframework.web.server.WebFilter;
import org.springframework.web.server.WebFilterChain;
import reactor.core.publisher.Mono;

import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Throttles the credential endpoints, which are the only ones worth brute-forcing.
 *
 * <p>Deliberately in-memory rather than Redis-backed. Spring Cloud Gateway's
 * {@code RequestRateLimiter} only ships a Redis implementation, because it assumes
 * several gateway instances sharing a counter. The MVP runs exactly one instance on one
 * machine, so a local counter is correct and saves a container, roughly 200 MB of RAM
 * and a failure mode on a laptop that is already running Xcode and Android Studio.
 *
 * <p>The limitation is real and bounded: this stops working the moment a second gateway
 * instance exists, because each would count separately. Distributed rate limiting with
 * Redis is recorded as deferred work in {@code docs/PROGRESS.md}. Anyone adding a second
 * instance must revisit this file.
 */
@Component
public class AuthRateLimitFilter implements WebFilter, Ordered {

    private static final Logger log = LoggerFactory.getLogger(AuthRateLimitFilter.class);
    private static final Duration WINDOW = Duration.ofMinutes(1);

    private final int maxAttemptsPerWindow;
    private final Map<String, Counter> counters = new ConcurrentHashMap<>();
    private final Clock clock;
    private final AtomicReference<Instant> nextSweep = new AtomicReference<>(Instant.MIN);

    @Autowired
    public AuthRateLimitFilter(@Value("${kapp.rate-limit.auth-attempts-per-minute:10}") int max) {
        this(max, Clock.systemUTC());
    }

    AuthRateLimitFilter(int max, Clock clock) {
        this.maxAttemptsPerWindow = max;
        this.clock = clock;
    }

    @Override
    public Mono<Void> filter(ServerWebExchange exchange, WebFilterChain chain) {
        String path = exchange.getRequest().getPath().value();
        if (!isCredentialEndpoint(path)) {
            return chain.filter(exchange);
        }

        String client = clientKey(exchange.getRequest());
        if (overLimit(client)) {
            // A redemption's address holds the pass's code, so the route is named, not the address.
            log.warn("Rate limit exceeded for {} on {}", client,
                    isVisitorPassRedemption(path) ? "/auth/visitor-passes/{code}/redeem" : path);
            return tooManyRequests(exchange);
        }
        return chain.filter(exchange);
    }

    /**
     * Not {@code /auth/refresh} or {@code /auth/logout}: a refresh token is 32 random bytes, past
     * guessing at any rate, and a campus behind one public address renews hundreds of sessions an
     * hour, which a per-address limit would refuse.
     */
    private static boolean isCredentialEndpoint(String path) {
        return path.equals("/auth/microsoft")
                || path.equals("/auth/login")
                // Replacing a password takes the current one, so it is guessed at like login.
                || path.equals("/auth/password")
                || path.equals("/auth/register")
                || path.equals("/auth/verify/resend")
                // A visitor pass code IS the credential - there is no account behind it -
                // so redeeming one is guessed at exactly the way a password is. The codes
                // are eight characters from a 32-letter alphabet, which is far too many to
                // brute-force at ten attempts a minute, and that is the point.
                || isVisitorPassRedemption(path);
    }

    /** {@code /auth/visitor-passes/{code}/redeem}, for any code. */
    private static boolean isVisitorPassRedemption(String path) {
        return path.startsWith("/auth/visitor-passes/") && path.endsWith("/redeem");
    }

    private boolean overLimit(String client) {
        Instant now = clock.instant();
        forgetEnded(now);
        Counter counter = counters.compute(client, (key, existing) ->
                existing == null || existing.ended(now)
                        ? new Counter(now)
                        : existing);
        return counter.hits.incrementAndGet() > maxAttemptsPerWindow;
    }

    /** Once a window, drops the callers whose window ended: every address that ever tried would stay otherwise. */
    private void forgetEnded(Instant now) {
        Instant due = nextSweep.get();
        if (now.isAfter(due) && nextSweep.compareAndSet(due, now.plus(WINDOW))) {
            counters.values().removeIf(counter -> counter.ended(now));
        }
    }

    int counted() {
        return counters.size();
    }

    /**
     * The request's remote address, and never {@code X-Forwarded-For} itself: behind a trusted proxy
     * {@code TrustedProxyHeaderTransformer} has already put the caller there, and from anyone else the header
     * is whatever the caller wrote.
     *
     * <p>The address the transformer leaves is unresolved - a host string with no {@code InetAddress} behind it -
     * so it is read as a string. Reading its {@code InetAddress} answered every request through a proxy with a
     * 500, the login included.
     */
    static String clientKey(ServerHttpRequest request) {
        InetSocketAddress remote = request.getRemoteAddress();
        if (remote == null) {
            return "unknown";
        }
        return remote.getAddress() != null ? remote.getAddress().getHostAddress() : remote.getHostString();
    }

    private static Mono<Void> tooManyRequests(ServerWebExchange exchange) {
        var response = exchange.getResponse();
        response.setStatusCode(HttpStatus.TOO_MANY_REQUESTS);
        response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
        // Matches the shared ApiError envelope the services return.
        String body = """
                {"timestamp":"%s","status":429,"error":"Too Many Requests",\
                "message":"Too many attempts. Try again in a minute.","path":"%s"}"""
                .formatted(Instant.now(), exchange.getRequest().getPath().value());
        return response.writeWith(Mono.just(
                response.bufferFactory().wrap(body.getBytes(StandardCharsets.UTF_8))));
    }

    /** Runs before routing, so a throttled request never reaches auth-service. */
    @Override
    public int getOrder() {
        return Ordered.HIGHEST_PRECEDENCE + 100;
    }

    private record Counter(Instant windowStart, AtomicInteger hits) {
        Counter(Instant windowStart) {
            this(windowStart, new AtomicInteger());
        }

        boolean ended(Instant now) {
            return windowStart.plus(WINDOW).isBefore(now);
        }
    }
}
