package co.edu.konradlorenz.kapp.report;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/** What the migrations leave behind: the collections a transaction writes to exist before the first write. */
class MigrationsTest extends AbstractReportTest {

    @Test
    void theCollectionsATransactionFirstWritesExistBeforeTheFirstWrite() {
        for (String name : new String[]{"reportOutbox", "reportAffected", "reportQuota", "reports", "reportEvents"}) {
            assertThat(mongoTemplate.collectionExists(name)).as(name).isTrue();
        }
    }

    @Test
    void theIndexesOfEveryStepAreThere() {
        var names = new java.util.ArrayList<String>();
        mongoTemplate.getCollection("reports").listIndexes().forEach(i -> names.add(i.getString("name")));
        assertThat(names).contains("ux_reports_open_key", "ix_reports_by_author", "ix_reports_by_status",
                "ix_reports_by_time");
        var changes = new java.util.ArrayList<String>();
        mongoTemplate.getCollection("reportAffectedChanges").listIndexes().forEach(i -> changes.add(i.getString("name")));
        assertThat(changes).contains("ix_affected_changes_by_user", "ttl_affected_changes");
    }
}
