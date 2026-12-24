package co.edu.konradlorenz.kapp.notification.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import co.edu.konradlorenz.kapp.notification.web.dto.MarkAllReadResult;
import co.edu.konradlorenz.kapp.notification.web.dto.NotificationDto;
import co.edu.konradlorenz.kapp.notification.web.dto.NotificationPageDto;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

/**
 * The caller's inbox. Every method takes the caller's id from the token (the controller passes it)
 * and puts it in every query, so no id a client sends can reach another person's notifications; an
 * id that is not the caller's is a 404, the same as one that does not exist.
 */
@Service
public class InboxService {

    public static final int DEFAULT_LIMIT = 20;
    public static final int MAX_LIMIT = 50;

    private final MongoTemplate mongo;
    private final Clock clock;
    private final Duration retention;

    public InboxService(MongoTemplate mongo, Clock clock,
                        @Value("${kapp.notification.retention}") Duration retention) {
        this.mongo = mongo;
        this.clock = clock;
        this.retention = retention;
    }

    public NotificationPageDto page(String userId, int limit, boolean unreadOnly, String cursor) {
        if (limit < 1 || limit > MAX_LIMIT) {
            throw new BusinessRuleException("El tamaño de página debe estar entre 1 y " + MAX_LIMIT + ".",
                    List.of(new ApiError.FieldIssue("limit", "must be between 1 and " + MAX_LIMIT)));
        }
        Instant now = clock.instant();
        List<Criteria> all = new ArrayList<>(live(userId, now));
        if (unreadOnly) {
            all.add(Criteria.where("read").is(false));
        }
        if (cursor != null && !cursor.isBlank()) {
            InboxCursor c = InboxCursor.decode(cursor, unreadOnly, now.minus(retention));
            all.add(new Criteria().orOperator(
                    Criteria.where("createdAt").lt(c.createdAt()),
                    new Criteria().andOperator(
                            Criteria.where("createdAt").is(c.createdAt()),
                            Criteria.where("_id").lt(c.i()))));
        }
        Query query = new Query(new Criteria().andOperator(all))
                .with(Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("_id")))
                .limit(limit + 1);

        List<StoredNotification> found = mongo.find(query, StoredNotification.class);
        boolean more = found.size() > limit;
        List<StoredNotification> items = more ? found.subList(0, limit) : found;
        String next = null;
        if (more) {
            StoredNotification last = items.get(items.size() - 1);
            next = InboxCursor.of(new InboxCursor.StoredLast(last.createdAt(), last.id()), unreadOnly)
                    .encode();
        }
        return new NotificationPageDto(items.stream().map(NotificationDto::of).toList(), next,
                unreadCount(userId));
    }

    public long unreadCount(String userId) {
        List<Criteria> all = new ArrayList<>(live(userId, clock.instant()));
        all.add(Criteria.where("read").is(false));
        return mongo.count(new Query(new Criteria().andOperator(all)), StoredNotification.class);
    }

    /** Idempotent: a notification already read keeps its first {@code readAt}. */
    public long markRead(String userId, String notificationId) {
        Instant now = clock.instant();
        Criteria mine = Criteria.where("_id").is(notificationId);
        List<Criteria> unread = new ArrayList<>(live(userId, now));
        unread.add(mine);
        unread.add(Criteria.where("read").is(false));
        mongo.updateFirst(new Query(new Criteria().andOperator(unread)),
                new Update().set("read", true).set("readAt", now), StoredNotification.class);

        List<Criteria> exists = new ArrayList<>(live(userId, now));
        exists.add(mine);
        if (!mongo.exists(new Query(new Criteria().andOperator(exists)), StoredNotification.class)) {
            throw new ResourceNotFoundException("Notification", notificationId);
        }
        return unreadCount(userId);
    }

    /** Marks what was created at or before {@code upTo} (and never after now); all when null. */
    public MarkAllReadResult markAllRead(String userId, Instant upTo) {
        Instant now = clock.instant();
        List<Criteria> all = new ArrayList<>(live(userId, now));
        all.add(Criteria.where("read").is(false));
        all.add(Criteria.where("createdAt").lte(upTo == null || upTo.isAfter(now) ? now : upTo));
        long updated = mongo.updateMulti(new Query(new Criteria().andOperator(all)),
                new Update().set("read", true).set("readAt", now), StoredNotification.class)
                .getModifiedCount();
        return new MarkAllReadResult(updated, unreadCount(userId));
    }

    /** The caller's, and not yet past {@code expiresAt}: the TTL index deletes a little later. */
    private static List<Criteria> live(String userId, Instant now) {
        return List.of(Criteria.where("userId").is(userId), Criteria.where("expiresAt").gt(now));
    }
}
