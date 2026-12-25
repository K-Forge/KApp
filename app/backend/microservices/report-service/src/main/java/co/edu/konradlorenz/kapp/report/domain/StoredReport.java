package co.edu.konradlorenz.kapp.report.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A damage report. {@code description} and {@code reportedBy*} are not for everybody: until maintenance validates
 * the report only its author and maintenance read the text, and the e-mail is maintenance's and the author's alone.
 * {@code reportedOn} is the calendar day in the campus's time zone, as an ISO date.
 *
 * <p>{@code openKey} exists only while the report is open: author, category and place in one string, under a
 * unique partial index, so the database itself refuses a second open report of the same damage. It is removed
 * when the report closes.
 */
@Document("reports")
public record StoredReport(
        @Id String id,
        String categoryCode,
        String description,
        String buildingCode,
        String buildingName,
        String floorCode,
        String floorName,
        String spaceCode,
        String spaceName,
        String reportedOn,
        ReportStatus status,
        String reportedBy,
        String reportedByEmail,
        Instant reportedAt,
        Instant statusChangedAt,
        int affectedCount,
        String openKey) {

    @Override
    public String toString() {
        // Never the text, nor the e-mail: a record's default toString would put both in a log line.
        return "StoredReport[id=" + id + ", status=" + status + "]";
    }
}
