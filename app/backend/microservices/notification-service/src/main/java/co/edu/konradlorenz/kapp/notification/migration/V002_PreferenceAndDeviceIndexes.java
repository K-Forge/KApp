package co.edu.konradlorenz.kapp.notification.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** Indexes of the preferences and the devices. Append-only, like every change unit. */
@ChangeUnit(id = "notification-preferences-devices-v002", order = "002", author = "kapp")
public class V002_PreferenceAndDeviceIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        // One preference per person and topic: its _id is "userId:topic", so this is the listing's read.
        mongo.getCollection("notificationPreferences").createIndex(
                Indexes.ascending("userId"), new IndexOptions().name("ix_preferences_user"));

        var devices = mongo.getCollection("notificationDevices");
        // A token belongs to one account at a time, and the database says so, not the code.
        devices.createIndex(Indexes.ascending("token"),
                new IndexOptions().unique(true).name("uk_devices_token"));
        // A person's devices, the least recently seen first when the cap needs one gone.
        devices.createIndex(
                Indexes.compoundIndex(Indexes.ascending("userId"), Indexes.ascending("lastSeenAt")),
                new IndexOptions().name("ix_devices_user_last_seen"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("notificationPreferences").dropIndex("ix_preferences_user");
        mongo.getCollection("notificationDevices").dropIndex("uk_devices_token");
        mongo.getCollection("notificationDevices").dropIndex("ix_devices_user_last_seen");
    }
}
