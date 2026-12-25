package co.edu.konradlorenz.kapp.report.migration;

import com.mongodb.MongoCommandException;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/**
 * Creates ahead of time the collections that are first written inside a transaction: the outbox, the people
 * affected and the quota of each account. A collection that is born inside a transaction makes two first writes at
 * once collide on creating it, so each exists before the first one. The outbox has no index: the one that suits it
 * is the one its future reader needs, and that reader does not exist yet. Append-only: add a new unit, never edit
 * this.
 */
@ChangeUnit(id = "report-collections-v004", order = "004", author = "kapp")
public class V004_ReportCollections {

    private static final int NAMESPACE_EXISTS = 48;

    @Execution
    public void execute(MongoTemplate mongo) {
        for (String name : new String[]{"reportOutbox", "reportAffected", "reportQuota"}) {
            create(mongo, name);
        }
    }

    private static void create(MongoTemplate mongo, String name) {
        if (mongo.collectionExists(name)) {
            return;
        }
        try {
            mongo.createCollection(name);
        } catch (RuntimeException e) {
            if (!alreadyThere(e)) {
                throw e;
            }
        }
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        // Nothing to undo: an empty collection harms nobody, and a full one is never dropped.
    }

    private static boolean alreadyThere(Throwable error) {
        for (Throwable t = error; t != null; t = t.getCause() == t ? null : t.getCause()) {
            if (t instanceof MongoCommandException command && command.getErrorCode() == NAMESPACE_EXISTS) {
                return true;
            }
        }
        return false;
    }
}
