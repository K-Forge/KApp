package co.edu.konradlorenz.kapp.user.notice;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A notice waiting to reach notification-service. Written in the same transaction as the change it
 * reports, so a change either leaves its notice or never happened. {@code id} is the root of the
 * idempotency key, so every retry of one message is the same call.
 *
 * <p>{@code DEAD} is a message notification-service refused with a 400: retrying it would repeat the
 * refusal for ever, so it is set aside, and what is logged about it carries no text of the notice.
 */
@Document("notificationOutbox")
public record OutboxMessage(
        @Id String id,
        String userId,
        String type,
        String title,
        String body,
        String targetKind,
        String targetId,
        Status status,
        int attempts,
        Instant nextAttemptAt,
        Instant createdAt) {

    public enum Status { PENDING, DEAD }

    public OutboxMessage retryAt(Instant when) {
        return new OutboxMessage(id, userId, type, title, body, targetKind, targetId, status, attempts + 1,
                when, createdAt);
    }

    public OutboxMessage dead() {
        return new OutboxMessage(id, userId, type, title, body, targetKind, targetId, Status.DEAD,
                attempts + 1, nextAttemptAt, createdAt);
    }
}
