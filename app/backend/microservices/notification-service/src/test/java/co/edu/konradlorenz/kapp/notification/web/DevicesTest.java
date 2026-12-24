package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Registering a phone for pushes, and the rules that keep a token with one person at a time. */
class DevicesTest extends AbstractNotificationTest {

    private static final String TOKEN = "fK3v9Qx0Rj2mAbCdEfGhIjKlMnOp-the-token-the-push-provider-gave";

    @BeforeEach
    void clearDevices() {
        mongoTemplate.remove(new Query(), StoredDevice.class);
    }

    private static MockHttpServletRequestBuilder register(String userId, String platform, String token) {
        return post("/api/notifications/me/devices").with(student(userId))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"platform\": \"%s\", \"token\": \"%s\"}".formatted(platform, token));
    }

    private long devicesOf(String userId) {
        return mongoTemplate.count(new Query(Criteria.where("userId").is(userId)), StoredDevice.class);
    }

    private StoredDevice byToken(String token) {
        return mongoTemplate.findOne(new Query(Criteria.where("token").is(token)), StoredDevice.class);
    }

    @Test
    @DisplayName("a new token is 201, and the answer never carries the token")
    void registersANewDevice() throws Exception {
        String body = mockMvc.perform(register(ANA, "ANDROID", TOKEN))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.platform").value("ANDROID"))
                .andExpect(jsonPath("$.registeredAt").exists())
                .andExpect(jsonPath("$.lastSeenAt").exists())
                .andExpect(jsonPath("$.token").doesNotExist())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(body).doesNotContain(TOKEN);
        assertThat(byToken(TOKEN).userId()).isEqualTo(ANA);
    }

    @Test
    @DisplayName("registering the same token again is 200, the same device, with lastSeenAt refreshed")
    void idempotentByToken() throws Exception {
        String first = mockMvc.perform(register(ANA, "ANDROID", TOKEN)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String id = read(first).get("id").asText();
        Instant before = byToken(TOKEN).lastSeenAt();

        mockMvc.perform(register(ANA, "ANDROID", TOKEN))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(id));
        assertThat(devicesOf(ANA)).isEqualTo(1);
        assertThat(byToken(TOKEN).lastSeenAt()).isAfterOrEqualTo(before);
    }

    @Test
    @DisplayName("the same phone signing in as somebody else moves its token to them and stops serving the first person")
    void aTokenChangesAccount() throws Exception {
        String anas = mockMvc.perform(register(ANA, "IOS", TOKEN)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String anasId = read(anas).get("id").asText();

        mockMvc.perform(register(LUIS, "IOS", TOKEN))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(org.hamcrest.Matchers.not(anasId)));

        assertThat(devicesOf(ANA)).isZero();
        assertThat(devicesOf(LUIS)).isEqualTo(1);
        assertThat(mongoTemplate.count(new Query(Criteria.where("token").is(TOKEN)), StoredDevice.class))
                .isEqualTo(1);
        // Ana's old id no longer names anything: removing it is still 204 and touches nobody.
        mockMvc.perform(delete("/api/notifications/me/devices/" + anasId).with(student(ANA)))
                .andExpect(status().isNoContent());
        assertThat(devicesOf(LUIS)).isEqualTo(1);
    }

    @Test
    @DisplayName("simultaneous registrations of one token by one person leave exactly one device")
    void simultaneousRegistrations() throws Exception {
        int callers = 6;
        ExecutorService pool = Executors.newFixedThreadPool(callers);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> statuses = new ArrayList<>();
        try {
            for (int i = 0; i < callers; i++) {
                statuses.add(pool.submit(() -> {
                    go.await();
                    return mockMvc.perform(register(ANA, "ANDROID", TOKEN)).andReturn()
                            .getResponse().getStatus();
                }));
            }
            go.countDown();
            for (Future<Integer> status : statuses) {
                assertThat(status.get()).isIn(200, 201);
            }
        } finally {
            pool.shutdownNow();
        }
        assertThat(mongoTemplate.count(new Query(Criteria.where("token").is(TOKEN)), StoredDevice.class))
                .isEqualTo(1);
    }

    @Test
    @DisplayName("a person holds at most 10 devices: the eleventh drops the one seen longest ago")
    void tenDevicesAtMost() throws Exception {
        Instant base = Instant.now().minus(10, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MILLIS);
        for (int i = 0; i < 10; i++) {
            Instant seen = base.plus(i, ChronoUnit.HOURS);
            mongoTemplate.insert(new StoredDevice("d-" + i, ANA, "ANDROID", "token-number-" + i + "-0000000000",
                    seen, seen));
        }
        mockMvc.perform(register(ANA, "ANDROID", TOKEN)).andExpect(status().isCreated());

        assertThat(devicesOf(ANA)).isEqualTo(10);
        assertThat(mongoTemplate.findById("d-0", StoredDevice.class)).isNull();
        assertThat(mongoTemplate.findById("d-1", StoredDevice.class)).isNotNull();
        assertThat(byToken(TOKEN)).isNotNull();
    }

    @Test
    @DisplayName("removing a device is 204 whether it was there, was removed already, or is somebody else's, which is left alone")
    void removeIsIdempotentAndPrivate() throws Exception {
        String created = mockMvc.perform(register(ANA, "ANDROID", TOKEN)).andReturn()
                .getResponse().getContentAsString();
        String id = read(created).get("id").asText();

        mockMvc.perform(delete("/api/notifications/me/devices/" + id).with(student(LUIS)))
                .andExpect(status().isNoContent());
        assertThat(devicesOf(ANA)).isEqualTo(1);

        mockMvc.perform(delete("/api/notifications/me/devices/" + id).with(student(ANA)))
                .andExpect(status().isNoContent());
        assertThat(devicesOf(ANA)).isZero();
        mockMvc.perform(delete("/api/notifications/me/devices/" + id).with(student(ANA)))
                .andExpect(status().isNoContent());
        mockMvc.perform(delete("/api/notifications/me/devices/does-not-exist").with(student(ANA)))
                .andExpect(status().isNoContent());
    }

    @Test
    @DisplayName("an unknown platform, a short token and a missing token are 400; a visitor is 403; no token is 401")
    void validationAndRoles() throws Exception {
        mockMvc.perform(register(ANA, "WINDOWS_PHONE", TOKEN)).andExpect(status().isBadRequest());
        mockMvc.perform(register(ANA, "IOS", "short")).andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/notifications/me/devices").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content("{\"platform\": \"IOS\"}"))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/notifications/me/devices").with(caller(ANA, "ROLE_GUEST"))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"platform\": \"IOS\", \"token\": \"" + TOKEN + "\"}"))
                .andExpect(status().isForbidden());
        mockMvc.perform(post("/api/notifications/me/devices")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"platform\": \"IOS\", \"token\": \"" + TOKEN + "\"}"))
                .andExpect(status().isUnauthorized());
        assertThat(mongoTemplate.count(new Query(), StoredDevice.class)).isZero();
    }
}
