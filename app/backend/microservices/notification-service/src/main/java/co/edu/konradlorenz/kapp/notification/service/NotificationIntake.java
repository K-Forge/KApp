package co.edu.konradlorenz.kapp.notification.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import co.edu.konradlorenz.kapp.notification.domain.TopicCatalog;
import co.edu.konradlorenz.kapp.notification.web.dto.InternalNotificationRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

/**
 * Where other services leave a notification, through {@code POST /internal/notifications}.
 *
 * <p>Idempotent by {@code idempotencyKey}, and the unique index decides, not a check made first:
 * two simultaneous calls with one key both try to insert, one succeeds and the other finds the
 * duplicate and returns what the first created. A key already used creates nothing, whatever the
 * rest of its body says.
 */
@Service
public class NotificationIntake {

    /** What was done: the notification, and whether this call created it. */
    public record Result(StoredNotification notification, boolean created) {
    }

    private final MongoTemplate mongo;
    private final TopicCatalog topics;
    private final Clock clock;
    private final Duration retention;

    public NotificationIntake(MongoTemplate mongo, TopicCatalog topics, Clock clock,
                              @Value("${kapp.notification.retention}") Duration retention) {
        this.mongo = mongo;
        this.topics = topics;
        this.clock = clock;
        this.retention = retention;
    }

    public Result leave(InternalNotificationRequest request) {
        var topic = topics.topicOfType(request.type()).orElseThrow(() -> new BusinessRuleException(
                "Unknown notification type", List.of(new ApiError.FieldIssue("type", "unknown type"))));

        // Milliseconds, as MongoDB keeps them: what a cursor holds is then exactly what is stored.
        Instant createdAt = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        StoredNotification fresh = new StoredNotification(UUID.randomUUID().toString(),
                request.userId().toString(), request.idempotencyKey(), request.type(), topic.code(),
                request.title(), request.body(), request.target().kind(), request.target().id(),
                false, null, createdAt, createdAt.plus(retention));
        try {
            mongo.insert(fresh);
            return new Result(fresh, true);
        } catch (DuplicateKeyException duplicate) {
            StoredNotification existing = mongo.findOne(
                    new Query(Criteria.where("idempotencyKey").is(request.idempotencyKey())),
                    StoredNotification.class);
            if (existing == null) {
                // Expired between the insert and the read: the key is free again, so this is a retry.
                throw duplicate;
            }
            return new Result(existing, false);
        }
    }
}
