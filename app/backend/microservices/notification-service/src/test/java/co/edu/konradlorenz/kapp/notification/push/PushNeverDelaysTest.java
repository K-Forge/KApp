package co.edu.konradlorenz.kapp.notification.push;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.time.Duration;
import java.time.Instant;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.TimeUnit;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertTimeoutPreemptively;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * The push runs off the request: a provider that never answers does not delay the 201, and when the
 * bounded queue is full the push is dropped while the notification is kept. One thread and a queue
 * of one make that exact: the first push runs, the second waits, the rest do not fit.
 */
@Import(PushNeverDelaysTest.Slow.class)
class PushNeverDelaysTest extends AbstractNotificationTest {

    /** A provider that holds every push until the test lets it go. */
    static class BlockedSender implements PushSender {
        volatile CountDownLatch release = new CountDownLatch(1);
        final List<String> started = new CopyOnWriteArrayList<>();

        @Override
        public Outcome send(String platform, String token, PushMessage message) {
            started.add(message.notificationId());
            try {
                release.await(30, TimeUnit.SECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            return Outcome.SENT;
        }
    }

    @TestConfiguration
    static class Slow {
        @Bean
        BlockedSender blockedSender() {
            return new BlockedSender();
        }

        @Bean
        PushExecutor pushExecutor() {
            return PushExecutor.bounded(1, 1);
        }
    }

    @Autowired
    BlockedSender sender;

    @BeforeEach
    void aPhone() {
        sender.release = new CountDownLatch(1);
        sender.started.clear();
        mongoTemplate.remove(new Query(), StoredDevice.class);
        Instant now = Instant.now();
        mongoTemplate.insert(new StoredDevice("d1", ANA, "ANDROID", "token-ana-1", now, now));
    }

    /** Lets the held pushes go and waits until no more start, so the next test begins with an idle pool. */
    @AfterEach
    void letGoAndDrain() throws InterruptedException {
        sender.release.countDown();
        int seen = -1;
        for (int quiet = 0; quiet < 8; ) {
            Thread.sleep(50);
            quiet = sender.started.size() == seen ? quiet + 1 : 0;
            seen = sender.started.size();
        }
    }

    private MockHttpServletRequestBuilder leave(String key) {
        return post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"userId": "%s", "idempotencyKey": "%s", "type": "ROLE_CHANGED",
                         "title": "Tu rol cambió", "body": "Ahora eres Profesor.",
                         "target": {"kind": "PROFILE"}}""".formatted(ANA, key));
    }

    @Test
    @DisplayName("a provider that never answers does not delay the 201")
    void aBlockedProviderDoesNotDelayTheAnswer() {
        assertTimeoutPreemptively(Duration.ofSeconds(10), () ->
                mockMvc.perform(leave("slow-1")).andExpect(status().isCreated()));
    }

    @Test
    @DisplayName("when the push queue is full the push is dropped, the call still answers 201 and the notice is kept")
    void aFullQueueDropsThePushOnly() throws Exception {
        for (int i = 1; i <= 4; i++) {
            mockMvc.perform(leave("full-" + i)).andExpect(status().isCreated());
        }
        sender.release.countDown();

        // One push ran and one waited in the queue; the other two did not fit.
        long deadline = System.currentTimeMillis() + 10_000;
        while (sender.started.size() < 2 && System.currentTimeMillis() < deadline) {
            Thread.sleep(25);
        }
        Thread.sleep(300); // a third push, if there were one, would have started by now
        assertThat(sender.started).hasSize(2);
        assertThat(mongoTemplate.count(new Query(),
                co.edu.konradlorenz.kapp.notification.domain.StoredNotification.class)).isEqualTo(4);
    }
}
