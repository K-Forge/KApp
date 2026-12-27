package co.edu.konradlorenz.kapp.auth.service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicReference;

/**
 * How many renewals one session may ask for in a minute. A client renews about once an access token's life, so
 * what reaches this is a client renewing in a loop. Kept in memory: there is one instance.
 */
class RenewalLimit {

    private static final Duration WINDOW = Duration.ofMinutes(1);

    private final int max;
    private final Clock clock;
    private final Map<String, Window> families = new ConcurrentHashMap<>();
    private final AtomicReference<Instant> nextSweep = new AtomicReference<>(Instant.MIN);

    RenewalLimit(int max, Clock clock) {
        this.max = max;
        this.clock = clock;
    }

    private record Window(Instant start, int hits) {
    }

    /** Counts one renewal; the time left in the window when it is one too many, otherwise null. */
    Duration refusedFor(String familyId) {
        Instant now = clock.instant();
        Instant due = nextSweep.get();
        if (now.isAfter(due) && nextSweep.compareAndSet(due, now.plus(WINDOW))) {
            families.values().removeIf(window -> window.start().plus(WINDOW).isBefore(now));
        }
        Window window = families.compute(familyId, (id, held) ->
                held == null || held.start().plus(WINDOW).isBefore(now)
                        ? new Window(now, 1)
                        : new Window(held.start(), Math.min(held.hits() + 1, max + 1)));
        return window.hits() > max ? Duration.between(now, window.start().plus(WINDOW)) : null;
    }
}
