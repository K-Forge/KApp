package co.edu.konradlorenz.kapp.report.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/**
 * The index of the list without a state, newest first: maintenance's first view. The lists by state use
 * {@code ix_reports_by_status} (read backwards for the queue to validate). Append-only: add a new unit, never edit
 * this.
 */
@ChangeUnit(id = "report-list-by-time-v005", order = "005", author = "kapp")
public class V005_ReportListByTime {

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.getCollection("reports").createIndex(
                Indexes.compoundIndex(Indexes.descending("reportedAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_reports_by_time"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("reports").dropIndex("ix_reports_by_time");
    }
}
