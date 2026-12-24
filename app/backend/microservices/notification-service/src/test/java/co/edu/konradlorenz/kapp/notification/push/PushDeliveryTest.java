package co.edu.konradlorenz.kapp.notification.push;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import co.edu.konradlorenz.kapp.notification.domain.StoredPreference;
import co.edu.konradlorenz.kapp.notification.domain.TopicCatalog;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * What the push does when a service leaves a notification, with a recording sender in the port and
 * a synchronous executor, so no test here depends on time. Timing has its own suite.
 */
@Import(PushDeliveryTest.Recording.class)
class PushDeliveryTest extends AbstractNotificationTest {

    /** Every push the service attempted, and the outcome to answer by token. */
    static class RecordingSender implements PushSender {
        record Sent(String platform, String token, PushMessage message) {
        }

        final List<Sent> sent = new CopyOnWriteArrayList<>();
        volatile String invalidToken;
        volatile String throwingToken;

        @Override
        public Outcome send(String platform, String token, PushMessage message) {
            sent.add(new Sent(platform, token, message));
            if (token.equals(throwingToken)) {
                throw new IllegalStateException("provider down for " + token);
            }
            return token.equals(invalidToken) ? Outcome.TOKEN_INVALID : Outcome.SENT;
        }
    }

    @TestConfiguration
    static class Recording {
        @Bean
        RecordingSender recordingSender() {
            return new RecordingSender();
        }

        @Bean
        PushExecutor pushExecutor() {
            return PushExecutor.synchronous();
        }

        /** ACCOUNT is locked; TESTING can be silenced. */
        @Bean
        @Primary
        TopicCatalog topicsWithOneToSilence() {
            return new TopicCatalog(List.of(
                    new TopicCatalog.Topic("ACCOUNT", true, List.of("ROLE_CHANGED", "PERMISSIONS_CHANGED")),
                    new TopicCatalog.Topic("TESTING", false, List.of("TEST_THING"))));
        }
    }

    @Autowired
    RecordingSender sender;

    @BeforeEach
    void reset() {
        sender.sent.clear();
        sender.invalidToken = null;
        sender.throwingToken = null;
        mongoTemplate.remove(new Query(), StoredDevice.class);
        mongoTemplate.remove(new Query(), StoredPreference.class);
    }

    private void device(String id, String userId, String token) {
        Instant now = Instant.now();
        mongoTemplate.insert(new StoredDevice(id, userId, "ANDROID", token, now, now));
    }

    private MockHttpServletRequestBuilder leave(String userId, String key) {
        return leave(userId, key, "ROLE_CHANGED");
    }

    private MockHttpServletRequestBuilder leave(String userId, String key, String type) {
        return post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"userId": "%s", "idempotencyKey": "%s", "type": "%s",
                         "title": "Tu rol cambió", "body": "Ahora eres Profesor.",
                         "target": {"kind": "PROFILE"}}""".formatted(userId, key, type));
    }

    private long devicesOf(String userId) {
        return mongoTemplate.count(new Query(Criteria.where("userId").is(userId)), StoredDevice.class);
    }

    @Test
    @DisplayName("a new notification is pushed to every phone of the person, and to nobody else's")
    void pushesToTheirPhones() throws Exception {
        device("d1", ANA, "token-ana-1");
        device("d2", ANA, "token-ana-2");
        device("d3", LUIS, "token-luis");

        mockMvc.perform(leave(ANA, "push-1")).andExpect(status().isCreated());

        assertThat(sender.sent).extracting(RecordingSender.Sent::token)
                .containsExactlyInAnyOrder("token-ana-1", "token-ana-2");
        assertThat(sender.sent.get(0).message().title()).isEqualTo("Tu rol cambió");
        assertThat(sender.sent.get(0).message().targetKind()).isEqualTo("PROFILE");
    }

    @Test
    @DisplayName("the same key again is 200 and pushes nothing: a producer's retry is not a second push")
    void aRetryDoesNotPushAgain() throws Exception {
        device("d1", ANA, "token-ana-1");

        mockMvc.perform(leave(ANA, "push-2")).andExpect(status().isCreated());
        mockMvc.perform(leave(ANA, "push-2")).andExpect(status().isOk());

        assertThat(sender.sent).hasSize(1);
    }

    @Test
    @DisplayName("a person without phones still gets the notification, and nothing is attempted")
    void noPhones() throws Exception {
        mockMvc.perform(leave(ANA, "push-3")).andExpect(status().isCreated());
        assertThat(sender.sent).isEmpty();
    }

    @Test
    @DisplayName("a locked topic is pushed whatever the person chose")
    void lockedTopicIsAlwaysPushed() throws Exception {
        device("d1", ANA, "token-ana-1");
        // ACCOUNT is locked: turning it off is refused, so the push is still on.
        mockMvc.perform(put("/api/notifications/me/preferences/ACCOUNT").with(student(ANA))
                .contentType(MediaType.APPLICATION_JSON).content("{\"push\": false}"))
                .andExpect(status().isBadRequest());

        mockMvc.perform(leave(ANA, "push-4")).andExpect(status().isCreated());

        assertThat(sender.sent).hasSize(1);
    }

    @Test
    @DisplayName("a topic the person silenced is not pushed, and the notification is still in the inbox")
    void aSilencedTopicIsNotPushedButIsStored() throws Exception {
        device("d1", ANA, "token-ana-1");
        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                .contentType(MediaType.APPLICATION_JSON).content("{\"push\": false}"))
                .andExpect(status().isOk());

        mockMvc.perform(leave(ANA, "push-silenced", "TEST_THING")).andExpect(status().isCreated());

        assertThat(sender.sent).isEmpty();
        assertThat(mongoTemplate.count(new Query(Criteria.where("userId").is(ANA)
                .and("type").is("TEST_THING")),
                co.edu.konradlorenz.kapp.notification.domain.StoredNotification.class)).isEqualTo(1);

        // Turned back on, the next one is pushed.
        mockMvc.perform(put("/api/notifications/me/preferences/TESTING").with(student(ANA))
                .contentType(MediaType.APPLICATION_JSON).content("{\"push\": true}"))
                .andExpect(status().isOk());
        mockMvc.perform(leave(ANA, "push-back-on", "TEST_THING")).andExpect(status().isCreated());
        assertThat(sender.sent).hasSize(1);
    }

    @Test
    @DisplayName("a token the provider rejects removes that device only")
    void invalidTokenRemovesTheDevice() throws Exception {
        device("d1", ANA, "token-bad");
        device("d2", ANA, "token-good");
        sender.invalidToken = "token-bad";

        mockMvc.perform(leave(ANA, "push-5")).andExpect(status().isCreated());

        assertThat(devicesOf(ANA)).isEqualTo(1);
        assertThat(mongoTemplate.findById("d2", StoredDevice.class)).isNotNull();
    }

    @Test
    @DisplayName("a sender that throws does not fail the call, and the other phones still get theirs")
    void aFailingSenderDoesNotBreakTheCall() throws Exception {
        device("d1", ANA, "token-boom");
        device("d2", ANA, "token-fine");
        sender.throwingToken = "token-boom";

        mockMvc.perform(leave(ANA, "push-6")).andExpect(status().isCreated());

        assertThat(new ArrayList<>(sender.sent)).extracting(RecordingSender.Sent::token)
                .containsExactlyInAnyOrder("token-boom", "token-fine");
        assertThat(devicesOf(ANA)).isEqualTo(2);
    }
}
