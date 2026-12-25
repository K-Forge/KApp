package co.edu.konradlorenz.kapp.report.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * "This also affects me": one person on one report. The id is both of them together, so the database itself keeps
 * a person from being counted twice, however many times and however fast they ask. The author is not here: the
 * report already counts them.
 */
@Document("reportAffected")
public record StoredAffected(@Id String id, String reportId, String userId, Instant at) {

    public static String idOf(String reportId, String userId) {
        return reportId + ":" + userId;
    }

    @Override
    public String toString() {
        return "StoredAffected[reportId=" + reportId + "]";
    }
}
