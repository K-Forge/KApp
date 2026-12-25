package co.edu.konradlorenz.kapp.lostandfound.notice;

import co.edu.konradlorenz.kapp.common.feign.InternalTokenInterceptor;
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
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Sends what the outbox holds to notification-service, outside every transaction: a notification-service that is
 * down, slow or refusing delays a notice and never blocks or undoes the change that left it.
 *
 * <p>Every attempt for one message is the same call with the same idempotency key. A 400 is the other service
 * refusing the message itself, which no retry changes: it is kept as {@code DEAD}. A 5xx, a 401 (a token not yet
 * configured over there) and a network error are retried, each wait longer than the last, up to an hour. The log names
 * the message id and type and the answer, never a person or the text. Whatever else goes wrong with one message
 * (a damaged one) is retried the same way and never stops the rest of the pass.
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

    public NotificationDispatcher(MongoTemplate mongo, NotificationOutbox outbox, Clock lostAndFoundClock,
                                  @Value("${kapp.lost-and-found.notification-service-url:}") String url,
                                  @Value("${kapp.internal.token:}") String token) {
        this.mongo = mongo;
        this.outbox = outbox;
        this.clock = lostAndFoundClock;
        this.token = token;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(3_000);
        factory.setReadTimeout(5_000);
        this.client = RestClient.builder().baseUrl(url == null ? "" : url).requestFactory(factory).build();
    }

    @Scheduled(fixedDelayString = "${kapp.lost-and-found.outbox.poll:5s}")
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
            Map<String, Object> target = new HashMap<>();
            target.put("kind", message.targetKind());
            target.put("id", message.targetId());
            client.post().uri("/internal/notifications")
                    .header(InternalTokenInterceptor.HEADER, token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(Map.of(
                            "idempotencyKey", "lost-and-found:" + message.id(),
                            "userId", message.userId(),
                            "type", message.type(),
                            "title", message.title(),
                            "body", message.body(),
                            "target", target))
                    .retrieve().toBodilessEntity();
            mongo.updateFirst(stillWaiting(message),
                    new Update().set("status", OutboxMessage.Status.SENT).set("sentAt", now), OutboxMessage.class);
            return true;
        } catch (RestClientResponseException refused) {
            if (refused.getStatusCode().value() == 400) {
                mongo.updateFirst(stillWaiting(message),
                        new Update().set("status", OutboxMessage.Status.DEAD).inc("attempts", 1), OutboxMessage.class);
                log.error("Outbox message {} ({}) was refused with 400 and is set aside", message.id(), message.type());
            } else {
                retryLater(message, now, "answered " + refused.getStatusCode().value());
            }
        } catch (ResourceAccessException unreachable) {
            retryLater(message, now, "unreachable");
        } catch (RuntimeException broken) {
            // A damaged message (or any other failure of the call) must not stop the ones behind it: it waits, and the
            // pass goes on. Only its class is logged: the exception's own text may carry data.
            retryLater(message, now, "failed with " + broken.getClass().getSimpleName());
        }
        return false;
    }

    private static Query stillWaiting(OutboxMessage message) {
        return new Query(Criteria.where("_id").is(message.id()).and("status").is(OutboxMessage.Status.PENDING));
    }

    private void retryLater(OutboxMessage message, Instant now, String why) {
        Duration wait = FIRST_WAIT.multipliedBy(1L << Math.min(message.attempts(), 20));
        if (wait.compareTo(LONGEST_WAIT) > 0) {
            wait = LONGEST_WAIT;
        }
        mongo.updateFirst(stillWaiting(message),
                new Update().set("nextAttemptAt", now.plus(wait)).inc("attempts", 1), OutboxMessage.class);
        log.warn("Outbox message {} ({}) not delivered: {}; next attempt in {}s", message.id(), message.type(), why,
                wait.toSeconds());
    }
}
