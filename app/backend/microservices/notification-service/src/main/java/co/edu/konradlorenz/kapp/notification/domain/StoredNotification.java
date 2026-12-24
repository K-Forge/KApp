package co.edu.konradlorenz.kapp.notification.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * One notification in a person's inbox. {@code createdAt} is set by this service when it receives
 * the call, with milliseconds (what MongoDB keeps), and orders the inbox together with {@code id}.
 * {@code expiresAt} is what the TTL index reads: the document disappears when it passes.
 *
 * <p>{@code title} and {@code body} are the push's text too, so they hold nothing academic and
 * nothing sensitive; the producer is responsible for that, and nothing here ever logs them.
 */
@Document("notifications")
public record StoredNotification(
        @Id String id,
        String userId,
        String idempotencyKey,
        String type,
        String topic,
        String title,
        String body,
        String targetKind,
        String targetId,
        boolean read,
        Instant readAt,
        Instant createdAt,
        Instant expiresAt) {
}
