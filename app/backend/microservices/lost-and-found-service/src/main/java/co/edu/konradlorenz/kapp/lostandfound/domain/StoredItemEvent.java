package co.edu.konradlorenz.kapp.lostandfound.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/** One line of an object's history. Written in the transaction of the change it records, and never changed or removed. */
@Document("itemEvents")
public record StoredItemEvent(
        @Id String id,
        String itemId,
        EventType type,
        Instant at,
        String actorId,
        String claimId,
        String reason) {
}
