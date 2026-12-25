package co.edu.konradlorenz.kapp.report.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** The index of the public list: a state, newest first. Append-only: add a new unit, never edit this. */
@ChangeUnit(id = "report-list-indexes-v002", order = "002", author = "kapp")
public class V002_ReportListIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.getCollection("reports").createIndex(Indexes.compoundIndex(Indexes.ascending("status"),
                Indexes.descending("reportedAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_reports_by_status"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("reports").dropIndex("ix_reports_by_status");
    }
}
