package co.edu.konradlorenz.kapp.notification.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.bson.Document;
import org.springframework.data.mongodb.core.MongoTemplate;

import java.util.concurrent.TimeUnit;

/**
 * Indexes of the inbox. Change units are append-only: never edit one that has run, add a new one.
 */
@ChangeUnit(id = "notification-indexes-v001", order = "001", author = "kapp")
public class V001_NotificationIndexes {

    private static final String COLLECTION = "notifications";

    @Execution
    public void execute(MongoTemplate mongo) {
        var notifications = mongo.getCollection(COLLECTION);

        // The idempotency key is unique across producers. Two simultaneous calls with one key race on
        // this index, not on a check in the code, so exactly one creates the notification.
        notifications.createIndex(Indexes.ascending("idempotencyKey"),
                new IndexOptions().unique(true).name("uk_notifications_idempotency_key"));

        // The inbox: one person's notifications, newest first, with _id to break a tie.
        notifications.createIndex(
                Indexes.compoundIndex(Indexes.ascending("userId"),
                        Indexes.descending("createdAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_notifications_inbox"));

        // The unread count and the unread filter read only the notifications still unread.
        notifications.createIndex(
                Indexes.compoundIndex(Indexes.ascending("userId"), Indexes.descending("createdAt")),
                new IndexOptions().name("ix_notifications_unread")
                        .partialFilterExpression(new Document("read", false)));

        // The retention: MongoDB deletes a document when expiresAt passes, with no job of ours to
        // stop running and leave old notices behind.
        notifications.createIndex(Indexes.ascending("expiresAt"),
                new IndexOptions().name("ttl_notifications_expires_at")
                        .expireAfter(0L, TimeUnit.SECONDS));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        var notifications = mongo.getCollection(COLLECTION);
        notifications.dropIndex("uk_notifications_idempotency_key");
        notifications.dropIndex("ix_notifications_inbox");
        notifications.dropIndex("ix_notifications_unread");
        notifications.dropIndex("ttl_notifications_expires_at");
    }
}
