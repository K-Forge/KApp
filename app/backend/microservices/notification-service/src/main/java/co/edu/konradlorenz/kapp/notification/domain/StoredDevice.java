package co.edu.konradlorenz.kapp.notification.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A phone that may receive a person's pushes. {@code token} is a secret of the phone: it is stored
 * because the push needs it, and it is never returned by the API and never logged. A device is told
 * apart by {@code id}.
 */
@Document("notificationDevices")
public record StoredDevice(
        @Id String id,
        String userId,
        String platform,
        String token,
        Instant registeredAt,
        Instant lastSeenAt) {
}
