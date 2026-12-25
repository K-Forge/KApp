package co.edu.konradlorenz.kapp.report.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * One time somebody really joined or left a report: what the limit of 60 an hour counts. A repeat that changed
 * nothing is not written. Not part of any report's history, and removed by the database after a day.
 */
@Document("reportAffectedChanges")
public record AffectedChange(@Id String id, String userId, Instant at) {

    @Override
    public String toString() {
        return "AffectedChange[id=" + id + "]";
    }
}
