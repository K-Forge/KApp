package co.edu.konradlorenz.kapp.notification.domain;

import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * What the service can notify about: each topic, whether it can be silenced, and the types that
 * belong to it. A type belongs to exactly one topic, and the topic of a notification comes from its
 * type, never from the producer.
 *
 * <p>The community topics arrive with their features (#61): adding one is a line here and a
 * contract note, with no new version.
 */
@Component
public class TopicCatalog {

    /** One topic of the settings screen. A {@code locked} topic's push cannot be turned off. */
    public record Topic(String code, boolean locked, List<String> types) {
    }

    public static final String ACCOUNT = "ACCOUNT";
    public static final String LOST_AND_FOUND = "LOST_AND_FOUND";
    public static final String DAMAGE_REPORTS = "DAMAGE_REPORTS";

    private final List<Topic> topics;
    private final Map<String, Topic> byType;

    public TopicCatalog() {
        this(List.of(
                new Topic(ACCOUNT, true, List.of("ROLE_CHANGED", "PERMISSIONS_CHANGED")),
                // Lost objects (#61). Not locked: a person may silence the push; the inbox keeps the notice anyway.
                new Topic(LOST_AND_FOUND, false,
                        List.of("CLAIM_CONFIRMED", "CLAIM_REJECTED", "CLAIM_CANCELLED", "HANDED_IN_DELIVERED")),
                // Damage reports (#397). Not locked, for the same reason.
                new Topic(DAMAGE_REPORTS, false,
                        List.of("REPORT_VALIDATED", "REPORT_STARTED", "REPORT_RESOLVED", "REPORT_DISMISSED"))));
    }

    /** For a test that needs a topic that is not locked. */
    public TopicCatalog(List<Topic> topics) {
        this.topics = List.copyOf(topics);
        this.byType = new java.util.HashMap<>();
        for (Topic topic : topics) {
            for (String type : topic.types()) {
                byType.put(type, topic);
            }
        }
    }

    /** In the order a settings screen shows them. */
    public List<Topic> all() {
        return topics;
    }

    public Optional<Topic> topicOfType(String type) {
        return Optional.ofNullable(byType.get(type));
    }

    public Optional<Topic> topic(String code) {
        return topics.stream().filter(t -> t.code().equals(code)).findFirst();
    }
}
