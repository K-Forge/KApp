package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredPreference;
import co.edu.konradlorenz.kapp.notification.domain.TopicCatalog;
import co.edu.konradlorenz.kapp.notification.service.PreferenceService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Push preferences by topic. Today's only topic is locked, so a second one, which can be silenced,
 * is added here: the community topics arrive with their features.
 */
@Import(PreferencesTest.WithASilencableTopic.class)
class PreferencesTest extends AbstractNotificationTest {

    @TestConfiguration
    static class WithASilencableTopic {
        @Bean
        @Primary
        TopicCatalog topicsWithOneToSilence() {
            return new TopicCatalog(List.of(
                    new TopicCatalog.Topic("ACCOUNT", true, List.of("ROLE_CHANGED", "PERMISSIONS_CHANGED")),
                    new TopicCatalog.Topic("TESTING", false, List.of("TEST_THING"))));
        }
    }

    @Autowired
    private PreferenceService preferences;

    @BeforeEach
    void clearPreferences() {
        mongoTemplate.remove(new Query(), StoredPreference.class);
    }

    private static String push(boolean value) {
        return "{\"push\": " + value + "}";
    }

    @Test
    @DisplayName("every topic is listed, in order, and a topic nobody touched is on")
    void listsEveryTopicOn() throws Exception {
        mockMvc.perform(get("/api/notifications/me/preferences").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.topics.length()").value(2))
                .andExpect(jsonPath("$.topics[0].topic").value("ACCOUNT"))
                .andExpect(jsonPath("$.topics[0].push").value(true))
                .andExpect(jsonPath("$.topics[0].locked").value(true))
                .andExpect(jsonPath("$.topics[1].topic").value("TESTING"))
                .andExpect(jsonPath("$.topics[1].push").value(true))
                .andExpect(jsonPath("$.topics[1].locked").value(false));
    }

    @Test
    @DisplayName("a topic that can be silenced is turned off and on by stating the value, and each person has their own")
    void setsAValue() throws Exception {
        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(false)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.push").value(false))
                .andExpect(jsonPath("$.locked").value(false));
        // Stating it again leaves it where it is: a retry cannot flip it back.
        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(false)))
                .andExpect(jsonPath("$.push").value(false));

        assertThat(preferences.pushEnabled(ANA, "TESTING")).isFalse();
        assertThat(preferences.pushEnabled(LUIS, "TESTING")).isTrue();
        mockMvc.perform(get("/api/notifications/me/preferences").with(student(LUIS)))
                .andExpect(jsonPath("$.topics[1].push").value(true));

        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(true)))
                .andExpect(jsonPath("$.push").value(true));
        assertThat(preferences.pushEnabled(ANA, "TESTING")).isTrue();
    }

    @Test
    @DisplayName("a locked topic cannot be turned off: 400, and it stays on")
    void lockedStaysOn() throws Exception {
        mockMvc.perform(put("/api/notifications/me/preferences/ACCOUNT").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(false)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("push"));
        mockMvc.perform(put("/api/notifications/me/preferences/ACCOUNT").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(true)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.push").value(true))
                .andExpect(jsonPath("$.locked").value(true));
        assertThat(preferences.pushEnabled(ANA, "ACCOUNT")).isTrue();
    }

    @Test
    @DisplayName("an unknown topic is 404, and a body with no push is 400")
    void unknownTopicAndBadBody() throws Exception {
        mockMvc.perform(put("/api/notifications/me/preferences/NOPE").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content(push(false)))
                .andExpect(status().isNotFound());
        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("a visitor with a day pass is 403 and no token is 401")
    void guestAndAnonymous() throws Exception {
        mockMvc.perform(get("/api/notifications/me/preferences").with(caller(ANA, "ROLE_GUEST")))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/notifications/me/preferences")).andExpect(status().isUnauthorized());
    }
}
