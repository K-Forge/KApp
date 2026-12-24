package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.common.feign.InternalTokenInterceptor;
import co.edu.konradlorenz.kapp.user.domain.StoredInstant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

/**
 * Sends what the outbox holds to notification-service, one message after another.
 *
 * <p>Every attempt for one message is the same call, with the same idempotency key, so a message
 * delivered twice (a crash between the answer and the delete) still leaves one notice. A 400 is the
 * service refusing the message itself, which no retry changes: it is set aside as {@code DEAD}. A
 * {@code 5xx}, a {@code 401} (a token not yet configured over there) and a network error are
 * retried, each wait longer than the last, up to an hour. The log names the message and the answer,
 * never the text of the notice.
 */
@Component
public class NotificationDispatcher {

    private static final Logger log = LoggerFactory.getLogger(NotificationDispatcher.class);
    private static final int BATCH = 20;
    private static final Duration FIRST_WAIT = Duration.ofSeconds(5);
    private static final Duration LONGEST_WAIT = Duration.ofHours(1);

    private final MongoTemplate mongo;
    private final NotificationOutbox outbox;
    private final Clock clock;
    private final RestClient client;
    private final String token;

    public NotificationDispatcher(MongoTemplate mongo, NotificationOutbox outbox, Clock clock,
                                  @Value("${kapp.user.notification-service-url:}") String url,
                                  @Value("${kapp.internal.token:}") String token) {
        this.mongo = mongo;
        this.outbox = outbox;
        this.clock = clock;
        this.token = token;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(3_000);
        factory.setReadTimeout(5_000);
        this.client = RestClient.builder().baseUrl(url == null ? "" : url).requestFactory(factory).build();
    }

    @Scheduled(fixedDelayString = "${kapp.user.outbox.poll:5s}")
    public void poll() {
        runOnce();
    }

    /** One pass over what is due. Returns how many messages were delivered. */
    public int runOnce() {
        if (!outbox.enabled()) {
            return 0;
        }
        Instant now = clock.instant();
        List<OutboxMessage> due = mongo.find(new Query(new Criteria().andOperator(
                        Criteria.where("status").is(OutboxMessage.Status.PENDING),
                        Criteria.where("nextAttemptAt").lte(now)))
                .with(Sort.by(Sort.Order.asc("createdAt"))).limit(BATCH), OutboxMessage.class);
        int delivered = 0;
        for (OutboxMessage message : due) {
            if (deliver(message, now)) {
                delivered++;
            }
        }
        return delivered;
    }

    private boolean deliver(OutboxMessage message, Instant now) {
        try {
            client.post().uri("/internal/notifications")
                    .header(InternalTokenInterceptor.HEADER, token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(Map.of(
                            "idempotencyKey", "user-profile:" + message.id(),
                            "userId", message.userId(),
                            "type", message.type(),
                            "title", message.title(),
                            "body", message.body(),
                            "target", targetOf(message)))
                    .retrieve().toBodilessEntity();
            mongo.remove(new Query(Criteria.where("_id").is(message.id())), OutboxMessage.class);
            return true;
        } catch (RestClientResponseException refused) {
            if (refused.getStatusCode().value() == 400) {
                // By id and still PENDING: a message replaced or delivered meanwhile is not brought back.
                mongo.updateFirst(stillWaiting(message),
                        new Update().set("status", OutboxMessage.Status.DEAD).inc("attempts", 1),
                        OutboxMessage.class);
                log.error("Outbox message {} ({}) was refused with 400 and is set aside", message.id(),
                        message.type());
            } else {
                retryLater(message, now, "answered " + refused.getStatusCode().value());
            }
        } catch (ResourceAccessException unreachable) {
            retryLater(message, now, "unreachable");
        }
        return false;
    }

    private static Map<String, Object> targetOf(OutboxMessage message) {
        var target = new java.util.HashMap<String, Object>();
        target.put("kind", message.targetKind());
        target.put("id", message.targetId());
        return target;
    }

    private static Query stillWaiting(OutboxMessage message) {
        return new Query(Criteria.where("_id").is(message.id())
                .and("status").is(OutboxMessage.Status.PENDING));
    }

    private void retryLater(OutboxMessage message, Instant now, String why) {
        Duration wait = FIRST_WAIT.multipliedBy(1L << Math.min(message.attempts(), 20));
        if (wait.compareTo(LONGEST_WAIT) > 0) {
            wait = LONGEST_WAIT;
        }
        // updateFirst, never save: a save would bring back a message that was replaced by a newer
        // notice, or delivered, while this attempt was in flight.
        mongo.updateFirst(stillWaiting(message),
                new Update().set("nextAttemptAt", StoredInstant.of(now.plus(wait))).inc("attempts", 1),
                OutboxMessage.class);
        log.warn("Outbox message {} ({}) not delivered: {}; next attempt in {}s", message.id(),
                message.type(), why, wait.toSeconds());
    }
}
