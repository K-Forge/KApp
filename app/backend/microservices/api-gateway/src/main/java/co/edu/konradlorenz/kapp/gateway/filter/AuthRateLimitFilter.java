package co.edu.konradlorenz.kapp.gateway.filter;

import io.netty.util.NetUtil;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.Ordered;
import org.springframework.http.server.PathContainer;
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
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Throttles the endpoints that take a credential.
 *
 * <p>Two kinds of limit. Per caller and minute, by address, or by the /64 of an IPv6 one. And, for all of them,
 * a cap on how many are in flight at once, which frees itself as they are answered: it protects the machine
 * without giving anybody a way to use up everybody's minute. A total per minute exists only for visitor passes,
 * the one thing here that is a code somebody could guess.
 *
 * <p>A caller whose address is the loopback or unknown is one the proxy in front did not name. A limit on that
 * address would be one limit for everybody, so there is none - except on passwords, which are guessed at and
 * are closed wherever the public can reach - and it is logged, once a window, so it shows.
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

    private final RateLimits limits;
    private final Map<String, Counter> counters = new ConcurrentHashMap<>();
    private final Clock clock;
    private final AtomicReference<Instant> nextSweep = new AtomicReference<>(Instant.MIN);
    private final AtomicReference<Instant> nextUnnamedWarning = new AtomicReference<>(Instant.MIN);
    private final AtomicInteger inFlight = new AtomicInteger();

    @Autowired
    public AuthRateLimitFilter(RateLimits limits) {
        this(limits, Clock.systemUTC());
    }

    AuthRateLimitFilter(RateLimits limits, Clock clock) {
        this.limits = limits;
        this.clock = clock;
    }

    /** One count a caller is held to: what it is kept under, and how many it allows in a window. */
    private record Allowance(String key, int max) {}

    @Override
    public Mono<Void> filter(ServerWebExchange exchange, WebFilterChain chain) {
        // Decoded, segment by segment and without path parameters: what the routes and the services match, so
        // that a path written another way is counted like the one it reaches.
        String path = decoded(exchange.getRequest());
        if (!isCredentialEndpoint(path)) {
            return chain.filter(exchange);
        }

        String client = clientKey(exchange.getRequest());
        Instant now = clock.instant();
        forgetEnded(now);
        // In this order, and stopping at the first that refuses: a request refused for its address spends
        // nothing of the total.
        for (Allowance allowance : allowances(path, client, now)) {
            Counter counter = count(allowance.key(), now);
            if (counter.hits.incrementAndGet() > allowance.max()) {
                log.warn("Rate limit exceeded for {} on {}", client,
                        isVisitorPassRedemption(path) ? "/auth/visitor-passes/{code}/redeem" : path);
                return tooManyRequests(exchange, Duration.between(now, counter.windowStart.plus(WINDOW)));
            }
        }
        if (inFlight.incrementAndGet() > limits.concurrent()) {
            inFlight.decrementAndGet();
            log.warn("Too many credential requests at once; {} refused", client);
            return tooManyRequests(exchange, Duration.ofSeconds(1));
        }
        return chain.filter(exchange).doFinally(signal -> inFlight.decrementAndGet());
    }

    private List<Allowance> allowances(String path, String client, Instant now) {
        boolean named = isNamed(client);
        if (!named && now.isAfter(nextUnnamedWarning.get())) {
            nextUnnamedWarning.set(now.plus(WINDOW));
            log.warn("A caller's address is the loopback or unknown: the proxy in front is not naming callers");
        }
        List<Allowance> allowances = new ArrayList<>();
        if (isVisitorPassRedemption(path)) {
            if (named) {
                allowances.add(new Allowance("visitor|" + client, limits.visitorPerAddress()));
            }
            allowances.add(new Allowance("code|" + path.toUpperCase(Locale.ROOT), limits.visitorPerCode()));
            allowances.add(new Allowance("visitors", limits.visitorTotal()));
        } else if (path.equals("/auth/microsoft")) {
            if (named) {
                allowances.add(new Allowance("microsoft|" + client, limits.microsoftPerAddress()));
            }
        } else if (path.equals("/auth/refresh")) {
            if (named) {
                allowances.add(new Allowance("refresh|" + client, limits.refreshPerAddress()));
            }
        } else {
            allowances.add(new Allowance("password|" + client, limits.authAttemptsPerMinute()));
        }
        return allowances;
    }

    private static String decoded(ServerHttpRequest request) {
        StringBuilder path = new StringBuilder();
        for (PathContainer.Element element : request.getPath().pathWithinApplication().elements()) {
            path.append(element instanceof PathContainer.PathSegment segment ? segment.valueToMatch() : element.value());
        }
        return path.toString();
    }

    /**
     * Not {@code /auth/logout}: it only ends a session, for whoever holds its token.
     */
    private static boolean isCredentialEndpoint(String path) {
        return path.equals("/auth/microsoft")
                // A refresh token is past guessing; what this stops is a client renewing in a loop.
                || path.equals("/auth/refresh")
                || path.equals("/auth/login")
                // Replacing a password takes the current one, so it is guessed at like login.
                || path.equals("/auth/password")
                || path.equals("/auth/register")
                || path.equals("/auth/verify/resend")
                // A visitor pass code IS the credential - there is no account behind it -
                // so redeeming one is guessed at exactly the way a password is. The codes
                // are eight characters from a 32-letter alphabet, which is far too many to
                // brute-force at these rates, and that is the point.
                || isVisitorPassRedemption(path);
    }

    /** {@code /auth/visitor-passes/{code}/redeem}, for any code. */
    private static boolean isVisitorPassRedemption(String path) {
        return path.startsWith("/auth/visitor-passes/") && path.endsWith("/redeem");
    }

    private Counter count(String key, Instant now) {
        return counters.compute(key, (k, existing) ->
                existing == null || existing.ended(now) ? new Counter(now) : existing);
    }

    private static boolean isNamed(String client) {
        return !(client.equals("unknown") || client.startsWith("127.") || client.equals("::1/64"));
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
        return perNetwork(remote.getAddress() != null ? remote.getAddress().getHostAddress() : remote.getHostString());
    }

    /** An IPv6 caller holds a whole /64 and can write any address in it, so the /64 is what is counted. */
    private static String perNetwork(String address) {
        byte[] bytes = address.indexOf(':') < 0 ? null : NetUtil.createByteArrayFromIpAddressString(address);
        if (bytes == null || bytes.length != 16) {
            return address;
        }
        if (isLoopback(bytes)) {
            return "::1/64";
        }
        Arrays.fill(bytes, 8, 16, (byte) 0);
        return NetUtil.bytesToIpAddress(bytes) + "/64";
    }

    private static boolean isLoopback(byte[] bytes) {
        for (int i = 0; i < 15; i++) {
            if (bytes[i] != 0) {
                return false;
            }
        }
        return bytes[15] == 1;
    }

    private static Mono<Void> tooManyRequests(ServerWebExchange exchange, Duration wait) {
        var response = exchange.getResponse();
        response.setStatusCode(HttpStatus.TOO_MANY_REQUESTS);
        response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
        response.getHeaders().set("Retry-After", String.valueOf(Math.max(1, wait.plusMillis(999).toSeconds())));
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
