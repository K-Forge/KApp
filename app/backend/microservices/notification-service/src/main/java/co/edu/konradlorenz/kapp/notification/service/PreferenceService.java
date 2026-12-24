package co.edu.konradlorenz.kapp.notification.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.notification.domain.StoredPreference;
import co.edu.konradlorenz.kapp.notification.domain.TopicCatalog;
import co.edu.konradlorenz.kapp.notification.web.dto.PreferencesDto;
import co.edu.konradlorenz.kapp.notification.web.dto.TopicPreferenceDto;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Push on or off by topic. A topic nobody touched is on, and a locked one cannot be turned off. The
 * preferences choose only the push: the inbox keeps every notification whatever they say.
 */
@Service
public class PreferenceService {

    private final MongoTemplate mongo;
    private final TopicCatalog topics;

    public PreferenceService(MongoTemplate mongo, TopicCatalog topics) {
        this.mongo = mongo;
        this.topics = topics;
    }

    public PreferencesDto list(String userId) {
        Map<String, StoredPreference> chosen = mongo
                .find(new Query(Criteria.where("userId").is(userId)), StoredPreference.class).stream()
                .collect(Collectors.toMap(StoredPreference::topic, Function.identity()));
        List<TopicPreferenceDto> all = topics.all().stream()
                .map(t -> new TopicPreferenceDto(t.code(), pushOf(t, chosen.get(t.code())), t.locked()))
                .toList();
        return new PreferencesDto(all);
    }

    /** States the value, never toggles it: a retried call cannot flip it back. */
    public TopicPreferenceDto set(String userId, String topicCode, boolean push) {
        TopicCatalog.Topic topic = topics.topic(topicCode)
                .orElseThrow(() -> new ResourceNotFoundException("Topic", topicCode));
        if (topic.locked()) {
            if (!push) {
                throw new BusinessRuleException("Los avisos de tu cuenta no se pueden desactivar.",
                        List.of(new ApiError.FieldIssue("push", "the topic is locked and stays on")));
            }
            return new TopicPreferenceDto(topic.code(), true, true);
        }
        mongo.save(new StoredPreference(StoredPreference.idOf(userId, topic.code()), userId,
                topic.code(), push));
        return new TopicPreferenceDto(topic.code(), push, false);
    }

    /** What the push will do for this person and topic. */
    public boolean pushEnabled(String userId, String topicCode) {
        return topics.topic(topicCode)
                .map(t -> pushOf(t, mongo.findById(StoredPreference.idOf(userId, t.code()),
                        StoredPreference.class)))
                .orElse(false);
    }

    private static boolean pushOf(TopicCatalog.Topic topic, StoredPreference chosen) {
        return topic.locked() || chosen == null || chosen.push();
    }
}
