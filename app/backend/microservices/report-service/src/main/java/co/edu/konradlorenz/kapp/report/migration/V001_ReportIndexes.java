package co.edu.konradlorenz.kapp.report.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.bson.Document;
import org.springframework.data.mongodb.core.MongoTemplate;

/**
 * Indexes of the reports and their history. Append-only: add a new unit, never edit this.
 *
 * <p>{@code ux_reports_open_key} is the rule "one open report of the same damage per person" kept by the database:
 * only an open report has an {@code openKey}, and two of them cannot share it, however the requests interleave.
 */
@ChangeUnit(id = "report-indexes-v001", order = "001", author = "kapp")
public class V001_ReportIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var reports = mongo.getCollection("reports");
        reports.createIndex(Indexes.ascending("openKey"), new IndexOptions().name("ux_reports_open_key").unique(true)
                .partialFilterExpression(new Document("openKey", new Document("$type", "string"))));
        // What one person sent lately: the limit of new reports in 24 hours, and their own list.
        reports.createIndex(Indexes.compoundIndex(Indexes.ascending("reportedBy"), Indexes.descending("reportedAt"),
                Indexes.descending("_id")), new IndexOptions().name("ix_reports_by_author"));
        // A report's history, oldest first.
        mongo.getCollection("reportEvents").createIndex(Indexes.compoundIndex(Indexes.ascending("reportId"),
                Indexes.ascending("at"), Indexes.ascending("_id")), new IndexOptions().name("ix_report_events_report"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("reports").dropIndex("ux_reports_open_key");
        mongo.getCollection("reports").dropIndex("ix_reports_by_author");
        mongo.getCollection("reportEvents").dropIndex("ix_report_events_report");
    }
}
