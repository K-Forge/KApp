package co.edu.konradlorenz.kapp.lostandfound.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * An object Reception holds. {@code description} and {@code handedInBy*} are for Reception only: no list a member
 * reads carries them. {@code foundOn} is the calendar day in the campus's time zone, as an ISO date.
 */
@Document("items")
public record StoredItem(
        @Id String id,
        String categoryCode,
        String description,
        String buildingCode,
        String buildingName,
        String floorCode,
        String floorName,
        String spaceCode,
        String spaceName,
        Instant foundAt,
        String foundOn,
        ItemStatus status,
        String handedInBy,
        String handedInByEmail,
        Instant handedInAt) {

    @Override
    public String toString() {
        // Never the description, nor the e-mail: a record's default toString would put both in a log line.
        return "StoredItem[id=" + id + ", status=" + status + "]";
    }
}
