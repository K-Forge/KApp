package co.edu.konradlorenz.kapp.report.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/** One line of a report's history. Written in the transaction of the move it records, and never changed or removed. */
@Document("reportEvents")
public record StoredReportEvent(
        @Id String id,
        String reportId,
        EventType type,
        Instant at,
        String actorId,
        ReportStatus fromStatus,
        ReportStatus toStatus,
        String reason) {

    @Override
    public String toString() {
        return "StoredReportEvent[id=" + id + ", type=" + type + "]";
    }
}
