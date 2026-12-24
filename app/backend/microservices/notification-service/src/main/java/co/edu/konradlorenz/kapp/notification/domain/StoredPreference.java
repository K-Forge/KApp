package co.edu.konradlorenz.kapp.notification.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

/**
 * A person's choice for one topic's push. Only a topic the person changed has a document: the rest
 * are on, so a topic added later starts on for everybody without a migration.
 */
@Document("notificationPreferences")
public record StoredPreference(@Id String id, String userId, String topic, boolean push) {

    public static String idOf(String userId, String topic) {
        return userId + ":" + topic;
    }
}
