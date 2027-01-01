package co.edu.konradlorenz.kapp.report.notice;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A notice waiting to reach notification-service, written in the transaction of the change it reports. Its id is the
 * id of the history event it comes from, so one event leaves at most one notice and every retry is the same call.
 * Nothing here is ever removed by the service: a sent message becomes {@code SENT} and a TTL index drops it later; one
 * the other service refused (a 400, which no retry changes) stays {@code DEAD}. The points events are apart, in
 * {@code reportOutbox}.
 */
@Document("notificationOutbox")
public record NoticeMessage(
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
        Instant createdAt,
        Instant sentAt) {

    public enum Status { PENDING, SENT, DEAD }

    @Override
    public String toString() {
        return "NoticeMessage[id=" + id + ", type=" + type + ", status=" + status + "]";
    }
}
