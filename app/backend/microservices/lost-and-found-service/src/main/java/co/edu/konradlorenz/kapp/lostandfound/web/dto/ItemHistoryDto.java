package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;
import java.util.List;

/** An object's history, oldest first, as Reception reads it. It only grows. */
public record ItemHistoryDto(String itemId, List<Event> events) {

    /** One line: what happened, when, who did it, to which claim, and Reception's reason where there is one. */
    public record Event(String id, String type, Instant at, String actorId, String claimId, String reason) {

        @Override
        public String toString() {
            return "Event[id=" + id + ", type=" + type + "]";
        }
    }
}
