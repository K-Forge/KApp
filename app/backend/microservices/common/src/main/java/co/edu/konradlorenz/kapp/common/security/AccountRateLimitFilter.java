package co.edu.konradlorenz.kapp.common.security;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/**
 * How many requests one account may make to one service in a minute. It runs after the token is verified, so only the
 * account itself spends its allowance; a request without a verified token is not counted here (the address limits in
 * front do that).
 *
 * <p>Counts are kept in memory, one fixed window a minute for each account, and forgotten when the window ends. Each
 * service counts on its own, and so would a second instance of one.
 */
public class AccountRateLimitFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(AccountRateLimitFilter.class);
    private static final Duration WINDOW = Duration.ofMinutes(1);

    private final int perMinute;
    private final Clock clock;
    private final ObjectMapper mapper;
    private final Map<String, Window> windows = new ConcurrentHashMap<>();
    private final AtomicReference<Instant> nextSweep = new AtomicReference<>(Instant.MIN);

    AccountRateLimitFilter(int perMinute, Clock clock, ObjectMapper mapper) {
        this.perMinute = perMinute;
        this.clock = clock;
        this.mapper = mapper;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        Authentication caller = SecurityContextHolder.getContext().getAuthentication();
        if (!(caller instanceof JwtAuthenticationToken token) || token.getToken().getSubject() == null) {
            chain.doFilter(request, response);
            return;
        }
        Instant now = clock.instant();
        forgetEnded(now);
        Window window = windows.compute(token.getToken().getSubject(),
                (account, kept) -> kept == null || kept.ended(now) ? new Window(now) : kept);
        int asked = window.hits.incrementAndGet();
        if (asked <= perMinute) {
            chain.doFilter(request, response);
            return;
        }
        // Once a window and an account, and without saying who: a loop would otherwise fill the log.
        if (asked == perMinute + 1) {
            log.warn("An account went over {} requests a minute", perMinute);
        }
        Duration wait = Duration.between(now, window.start.plus(WINDOW));
        response.setStatus(HttpStatus.TOO_MANY_REQUESTS.value());
        response.setHeader("Retry-After", String.valueOf(Math.max(1, wait.plusMillis(999).toSeconds())));
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setCharacterEncoding(StandardCharsets.UTF_8.name());
        mapper.writeValue(response.getOutputStream(), ApiError.of(HttpStatus.TOO_MANY_REQUESTS.value(),
                HttpStatus.TOO_MANY_REQUESTS.getReasonPhrase(), "Demasiadas solicitudes. Intenta de nuevo en un minuto.",
                request.getRequestURI(), List.of()));
    }

    private void forgetEnded(Instant now) {
        Instant due = nextSweep.get();
        if (!now.isBefore(due) && nextSweep.compareAndSet(due, now.plus(WINDOW))) {
            windows.values().removeIf(window -> window.ended(now));
        }
    }

    int counted() {
        return windows.size();
    }

    private static final class Window {
        private final Instant start;
        private final AtomicInteger hits = new AtomicInteger();

        private Window(Instant start) {
            this.start = start;
        }

        private boolean ended(Instant now) {
            return !now.isBefore(start.plus(WINDOW));
        }
    }
}
