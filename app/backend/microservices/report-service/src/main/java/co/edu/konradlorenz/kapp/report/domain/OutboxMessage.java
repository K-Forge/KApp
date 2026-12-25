package co.edu.konradlorenz.kapp.report.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A fact for another service, written in the same transaction as the move that caused it and read later by whoever
 * delivers it (nobody yet: {@code points-service} does not exist). It never carries a text, an e-mail or a reason:
 * an account, a report, a kind and an amount, and nothing a person typed.
 *
 * <p><b>For whoever builds {@code points-service}:</b> the points are earned by validating, once per report, and are
 * kept if the report is dismissed afterwards ({@code VALIDATED} to {@code DISMISSED} is allowed). Nothing here takes
 * them back, and no later event does either.
 *
 * <p>The id is the kind and the report together, so the database itself keeps one points event per report.
 */
@Document("reportOutbox")
public record OutboxMessage(@Id String id, String kind, String userId, String reportId, int points, Instant at) {

    public static final String REPORT_VALIDATED = "REPORT_VALIDATED";

    public static OutboxMessage validated(String reportId, String authorId, int points, Instant at) {
        return new OutboxMessage(REPORT_VALIDATED + ":" + reportId, REPORT_VALIDATED, authorId, reportId, points, at);
    }

    @Override
    public String toString() {
        return "OutboxMessage[id=" + id + "]";
    }
}
