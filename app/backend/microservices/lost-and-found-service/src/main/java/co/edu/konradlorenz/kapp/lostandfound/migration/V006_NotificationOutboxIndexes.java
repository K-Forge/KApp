package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

import java.util.concurrent.TimeUnit;

/**
 * What the dispatcher reads (the pending messages that are due) and the TTL that drops a message a week after it was
 * sent. {@code sentAt} exists only on a {@code SENT} message, so a pending or {@code DEAD} one is never dropped, and no
 * other collection has a TTL. Append-only: never edit.
 */
@ChangeUnit(id = "lost-and-found-notification-outbox-v006", order = "006", author = "kapp")
public class V006_NotificationOutboxIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var outbox = mongo.getCollection("notificationOutbox");
        outbox.createIndex(Indexes.compoundIndex(Indexes.ascending("status"), Indexes.ascending("nextAttemptAt")),
                new IndexOptions().name("ix_outbox_due"));
        outbox.createIndex(Indexes.ascending("sentAt"),
                new IndexOptions().name("ttl_outbox_sent").expireAfter(7L, TimeUnit.DAYS));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("notificationOutbox").dropIndex("ix_outbox_due");
        mongo.getCollection("notificationOutbox").dropIndex("ttl_outbox_sent");
    }
}
