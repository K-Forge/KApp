package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.user.domain.StoredInstant;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.UUID;

/**
 * Where a change leaves the notices it owes. With no notification-service address configured it is
 * off: nothing is written and nothing fails, so a server that has not been given one behaves exactly
 * as it did before this existed.
 */
@Component
public class NotificationOutbox {

    private final MongoTemplate mongo;
    private final boolean enabled;

    public NotificationOutbox(MongoTemplate mongo,
                              @Value("${kapp.user.notification-service-url:}") String url) {
        this.mongo = mongo;
        this.enabled = url != null && !url.isBlank();
    }

    public boolean enabled() {
        return enabled;
    }

    /**
     * Joins the transaction the caller opened: the messages commit with the change, or not at all.
     *
     * <p>A new notice replaces the ones of the same type this person still has waiting. Otherwise an
     * older one, held back by a retry, could arrive after the newer and say something no longer true
     * ("you are now a Student" after "you are now a Professor").
     */
    public void add(String userId, List<Notice> notices) {
        for (Notice notice : notices) {
            mongo.remove(new Query(Criteria.where("userId").is(userId).and("type").is(notice.type())
                    .and("status").is(OutboxMessage.Status.PENDING)), OutboxMessage.class);
            var now = StoredInstant.now();
            mongo.insert(new OutboxMessage(UUID.randomUUID().toString(), userId, notice.type(),
                    notice.title(), notice.body(), notice.targetKind(), notice.targetId(),
                    OutboxMessage.Status.PENDING, 0, now, now));
        }
    }
}
