package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.mongodb.core.index.IndexInfo;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** {@code POST /internal/notifications}: the token gate, idempotency by key and the type that sets the topic. */
class InternalNotificationTest extends AbstractNotificationTest {

    static String body(String key, String userId, String type, String title) {
        return """
                {"idempotencyKey": "%s", "userId": "%s", "type": "%s", "title": "%s",
                 "body": "Un administrador te asignó el rol de Profesor.",
                 "target": {"kind": "PROFILE", "id": null}}""".formatted(key, userId, type, title);
    }

    private MockHttpServletRequestBuilder withToken(String content) {
        return post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                .contentType(MediaType.APPLICATION_JSON).content(content);
    }

    private long stored(String key) {
        return mongoTemplate.count(new Query(Criteria.where("idempotencyKey").is(key)), StoredNotification.class);
    }

    @Test
    @DisplayName("no token and a wrong token are 401, and nothing is stored")
    void tokenGate() throws Exception {
        String content = body("gate-1", ANA, "ROLE_CHANGED", "Tu rol cambió");
        mockMvc.perform(post("/internal/notifications").contentType(MediaType.APPLICATION_JSON).content(content))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post("/internal/notifications").header("X-Internal-Token", "not-the-secret")
                        .contentType(MediaType.APPLICATION_JSON).content(content))
                .andExpect(status().isUnauthorized());
        assertThat(stored("gate-1")).isZero();
    }

    @Test
    @DisplayName("a user's bearer token does not open the internal endpoint")
    void aUserTokenIsNotTheInternalToken() throws Exception {
        mockMvc.perform(post("/internal/notifications").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body("gate-2", ANA, "ROLE_CHANGED", "Tu rol cambió")))
                .andExpect(status().isUnauthorized());
    }

    @Test
    @DisplayName("the first call creates the notification; its topic comes from its type and createdAt from this service")
    void creates() throws Exception {
        mockMvc.perform(withToken(body("create-1", ANA, "PERMISSIONS_CHANGED", "Tus permisos cambiaron")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.type").value("PERMISSIONS_CHANGED"))
                .andExpect(jsonPath("$.topic").value("ACCOUNT"))
                .andExpect(jsonPath("$.read").value(false))
                .andExpect(jsonPath("$.target.kind").value("PROFILE"));

        StoredNotification saved = mongoTemplate.findOne(
                new Query(Criteria.where("idempotencyKey").is("create-1")), StoredNotification.class);
        assertThat(saved.userId()).isEqualTo(ANA);
        assertThat(Duration.between(saved.createdAt(), saved.expiresAt())).isEqualTo(Duration.ofDays(90));
        assertThat(Duration.between(saved.createdAt(), java.time.Instant.now()).abs())
                .isLessThan(Duration.ofMinutes(1));
    }

    @Test
    @DisplayName("a repeated key answers 200 with the notification already created and creates nothing, whatever else the body says")
    void idempotent() throws Exception {
        String first = mockMvc.perform(withToken(body("same-key", ANA, "ROLE_CHANGED", "Tu rol cambió")))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String firstId = read(first).get("id").asText();

        mockMvc.perform(withToken(body("same-key", LUIS, "PERMISSIONS_CHANGED", "Otro título")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(firstId))
                .andExpect(jsonPath("$.title").value("Tu rol cambió"));
        assertThat(stored("same-key")).isEqualTo(1);
    }

    @Test
    @DisplayName("two simultaneous calls with one key leave exactly one notification")
    void simultaneousCallsWithTheSameKey() throws Exception {
        int callers = 8;
        ExecutorService pool = Executors.newFixedThreadPool(callers);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> statuses = new ArrayList<>();
        try {
            for (int i = 0; i < callers; i++) {
                statuses.add(pool.submit(() -> {
                    go.await();
                    ResultActions result = mockMvc.perform(
                            withToken(body("race-key", ANA, "ROLE_CHANGED", "Tu rol cambió")));
                    return result.andReturn().getResponse().getStatus();
                }));
            }
            go.countDown();
            List<Integer> codes = new ArrayList<>();
            for (Future<Integer> status : statuses) {
                codes.add(status.get());
            }
            assertThat(codes).containsOnly(201, 200);
            assertThat(codes.stream().filter(c -> c == 201).count()).isEqualTo(1);
        } finally {
            pool.shutdownNow();
        }
        assertThat(stored("race-key")).isEqualTo(1);
    }

    @Test
    @DisplayName("a type the service does not know is 400 and stores nothing")
    void unknownType() throws Exception {
        mockMvc.perform(withToken(body("unknown-1", ANA, "NOT_A_TYPE", "Hola")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("type"));
        assertThat(stored("unknown-1")).isZero();
    }

    @Test
    @DisplayName("a malformed body is 400: no user id, a title past 80 characters, a key past 100")
    void invalidBodies() throws Exception {
        mockMvc.perform(withToken("""
                {"idempotencyKey": "bad-1", "type": "ROLE_CHANGED", "title": "t", "body": "b",
                 "target": {"kind": "PROFILE", "id": null}}"""))
                .andExpect(status().isBadRequest());
        mockMvc.perform(withToken(body("bad-2", ANA, "ROLE_CHANGED", "x".repeat(81))))
                .andExpect(status().isBadRequest());
        mockMvc.perform(withToken(body("k".repeat(101), ANA, "ROLE_CHANGED", "Tu rol cambió")))
                .andExpect(status().isBadRequest());
        mockMvc.perform(withToken(body("bad-3", "not-a-uuid", "ROLE_CHANGED", "Tu rol cambió")))
                .andExpect(status().isBadRequest());
        assertThat(mongoTemplate.count(new Query(), StoredNotification.class)).isZero();
    }

    @Test
    @DisplayName("the migration created the unique key and the TTL that deletes expired notices")
    void indexes() {
        List<IndexInfo> indexes = mongoTemplate.indexOps(StoredNotification.class).getIndexInfo();
        assertThat(indexes).anySatisfy(i -> {
            assertThat(i.getName()).isEqualTo("uk_notifications_idempotency_key");
            assertThat(i.isUnique()).isTrue();
        });
        assertThat(indexes).anySatisfy(i -> {
            assertThat(i.getName()).isEqualTo("ttl_notifications_expires_at");
            assertThat(i.getExpireAfter()).contains(Duration.ZERO);
        });
    }
}
