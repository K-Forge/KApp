package co.edu.konradlorenz.kapp.user.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** What the dispatcher reads: the pending messages that are due. Append-only, like every change unit. */
@ChangeUnit(id = "user-notification-outbox-v005", order = "005", author = "kapp")
public class V005_NotificationOutboxIndex {

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.getCollection("notificationOutbox").createIndex(
                Indexes.compoundIndex(Indexes.ascending("status"), Indexes.ascending("nextAttemptAt")),
                new IndexOptions().name("ix_outbox_due"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("notificationOutbox").dropIndex("ix_outbox_due");
    }
}
