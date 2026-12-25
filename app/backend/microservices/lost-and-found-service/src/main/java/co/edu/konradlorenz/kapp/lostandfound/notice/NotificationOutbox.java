package co.edu.konradlorenz.kapp.lostandfound.notice;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;

/**
 * Where a change leaves the notices it owes. With no notification-service address configured it is off: nothing is
 * written and nothing fails, so the service behaves as it did before this existed, and no queue grows. (Turning it on
 * later does not send notices for what happened while it was off.)
 */
@Component
public class NotificationOutbox {

    private final MongoTemplate mongo;
    private final Clock clock;
    private final boolean enabled;

    public NotificationOutbox(MongoTemplate mongo, Clock lostAndFoundClock,
                              @Value("${kapp.lost-and-found.notification-service-url:}") String url) {
        this.mongo = mongo;
        this.clock = lostAndFoundClock;
        this.enabled = url != null && !url.isBlank();
    }

    public boolean enabled() {
        return enabled;
    }

    /**
     * Joins the transaction the caller opened: the notice commits with the change, or not at all. {@code eventId} is
     * the history event of the change and becomes the message's id (and the root of its idempotency key).
     */
    public void add(String eventId, String userId, Notice notice) {
        if (!enabled) {
            return;
        }
        Instant now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        mongo.insert(new OutboxMessage(eventId, userId, notice.type(), notice.title(), notice.body(),
                notice.targetKind(), notice.targetId(), OutboxMessage.Status.PENDING, 0, now, now, null));
    }
}
