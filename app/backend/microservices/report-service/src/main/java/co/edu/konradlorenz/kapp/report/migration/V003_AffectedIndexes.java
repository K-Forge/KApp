package co.edu.konradlorenz.kapp.report.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

import java.util.concurrent.TimeUnit;

/**
 * Indexes of the people affected. The affected documents need none beyond their id (report and person together).
 * The log of changes is read by person and time, and the database removes a line after a day: the limit looks
 * back one hour only.
 */
@ChangeUnit(id = "report-affected-indexes-v003", order = "003", author = "kapp")
public class V003_AffectedIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var changes = mongo.getCollection("reportAffectedChanges");
        changes.createIndex(Indexes.compoundIndex(Indexes.ascending("userId"), Indexes.ascending("at")),
                new IndexOptions().name("ix_affected_changes_by_user"));
        changes.createIndex(Indexes.ascending("at"),
                new IndexOptions().name("ttl_affected_changes").expireAfter(1L, TimeUnit.DAYS));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("reportAffectedChanges").dropIndex("ix_affected_changes_by_user");
        mongo.getCollection("reportAffectedChanges").dropIndex("ttl_affected_changes");
    }
}
