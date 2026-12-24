package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.common.feign.InternalTokenInterceptor;
import co.edu.konradlorenz.kapp.user.domain.UserRole;
import com.fasterxml.jackson.databind.JsonNode;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doCallRealMethod;
import static org.mockito.Mockito.doThrow;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * The outbox on, with a stub standing in for notification-service: what a change writes, in the
 * transaction of the change, and how the dispatcher delivers it, retries it or sets it aside.
 */
@TestPropertySource(properties = "kapp.user.outbox.poll=1h")
class OutboxOnTest extends AbstractOutboxTest {

    /** What the stub received. */
    record Call(String token, JsonNode body) {
    }

    private static final List<Call> CALLS = new CopyOnWriteArrayList<>();
    private static final AtomicInteger ANSWER = new AtomicInteger(201);
    /** Runs while the stub holds a request, before it answers: a change that lands mid-attempt. */
    private static volatile Runnable DURING_ATTEMPT = () -> { };
    private static final HttpServer STUB = startStub();

    private static HttpServer startStub() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/internal/notifications", exchange -> {
                String raw = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
                CALLS.add(new Call(exchange.getRequestHeaders().getFirst(InternalTokenInterceptor.HEADER),
                        new com.fasterxml.jackson.databind.ObjectMapper().readTree(raw)));
                DURING_ATTEMPT.run();
                exchange.sendResponseHeaders(ANSWER.get(), -1);
                exchange.close();
            });
            server.start();
            return server;
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    @DynamicPropertySource
    static void notificationAddress(DynamicPropertyRegistry registry) {
        registry.add("kapp.user.notification-service-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
    }

    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @MockitoSpyBean
    private NotificationOutbox outbox;

    @Autowired
    private NotificationDispatcher dispatcher;

    @BeforeEach
    void resetStub() {
        CALLS.clear();
        ANSWER.set(201);
        DURING_ATTEMPT = () -> { };
    }

    @Test
    @DisplayName("a role change writes its notice with the change, and nothing is sent until the dispatcher runs")
    void roleChangeWritesTheNotice() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));

        changeRoles("p-1", "ROLE_STAFF");

        assertThat(outbox()).hasSize(1);
        OutboxMessage message = outboxOf("ROLE_CHANGED");
        assertThat(message.userId()).isEqualTo("p-1");
        assertThat(message.status()).isEqualTo(OutboxMessage.Status.PENDING);
        assertThat(message.title()).isEqualTo("Tu rol cambió");
        assertThat(CALLS).isEmpty();
    }

    @Test
    @DisplayName("the dispatcher sends it with the internal token and a key made from the message, then forgets it")
    void deliversAndForgets() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_STAFF");
        String id = outbox().get(0).id();

        assertThat(dispatcher.runOnce()).isEqualTo(1);

        assertThat(CALLS).hasSize(1);
        assertThat(CALLS.get(0).token()).isEqualTo(INTERNAL_TOKEN);
        JsonNode body = CALLS.get(0).body();
        assertThat(body.get("idempotencyKey").asText()).isEqualTo("user-profile:" + id);
        assertThat(body.get("userId").asText()).isEqualTo("p-1");
        assertThat(body.get("type").asText()).isEqualTo("ROLE_CHANGED");
        assertThat(body.get("target").get("kind").asText()).isEqualTo("PROFILE");
        assertThat(body.toString()).doesNotContain("laura.gomez", "Gómez");
        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("a 5xx, a 401 and an unreachable service are retried, with a growing wait and the same key")
    void retriesWithGrowingWait() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_STAFF");
        String id = outbox().get(0).id();

        for (int status : new int[] {503, 401}) {
            ANSWER.set(status);
            makeDue(id);
            assertThat(dispatcher.runOnce()).isZero();
        }
        OutboxMessage waiting = outbox().get(0);
        assertThat(waiting.status()).isEqualTo(OutboxMessage.Status.PENDING);
        assertThat(waiting.attempts()).isEqualTo(2);
        assertThat(waiting.nextAttemptAt()).isAfter(Instant.now().plus(5, ChronoUnit.SECONDS));

        // Not due yet: nothing is sent.
        int before = CALLS.size();
        assertThat(dispatcher.runOnce()).isZero();
        assertThat(CALLS).hasSize(before);

        ANSWER.set(201);
        makeDue(id);
        assertThat(dispatcher.runOnce()).isEqualTo(1);
        assertThat(CALLS).extracting(c -> c.body().get("idempotencyKey").asText())
                .containsOnly("user-profile:" + id);
        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("a 400 is final: the message is set aside and never sent again")
    void aRefusalIsFinal() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_STAFF");
        String id = outbox().get(0).id();

        ANSWER.set(400);
        assertThat(dispatcher.runOnce()).isZero();
        assertThat(outbox().get(0).status()).isEqualTo(OutboxMessage.Status.DEAD);

        int sent = CALLS.size();
        ANSWER.set(201);
        makeDue(id);
        assertThat(dispatcher.runOnce()).isZero();
        assertThat(CALLS).hasSize(sent);
        assertThat(outbox()).hasSize(1);
    }

    @Test
    @DisplayName("the notice is saved with the change or not at all: if the outbox fails, the roles do not change")
    void theChangeAndItsNoticeAreOneTransaction() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        doThrow(new IllegalStateException("the outbox is down")).when(outbox).add(any(), any());

        mockMvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .put("/internal/users/{id}/roles", "p-1")
                        .header(InternalTokenInterceptor.HEADER, INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content("{\"roles\": [\"ROLE_STAFF\"]}"))
                .andExpect(status().is5xxServerError());

        assertThat(reload("p-1").roles()).containsExactly(UserRole.ROLE_PROFESSOR);
        assertThat(outbox()).isEmpty();
        doCallRealMethod().when(outbox).add(any(), any());
    }

    @Test
    @DisplayName("a change that moves no role writes nothing, and a profile just created owes nobody a notice")
    void noChangeNoNotice() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_PROFESSOR");
        assertThat(outbox()).isEmpty();

        mockMvc.perform(post("/internal/users")
                        .header(InternalTokenInterceptor.HEADER, INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content("""
                                {"email": "nuevo@konradlorenz.edu.co", "firstName": "Nuevo",
                                 "lastName": "Miembro", "roles": ["ROLE_STUDENT"]}"""))
                .andExpect(status().isOk());
        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("a sign-in that changes the directory's role writes the notice, and a permission change writes the other one")
    void upsertAndPermissions() throws Exception {
        save(student("p-2", "pepito.perez@konradlorenz.edu.co", "Pepito", "Perez"));

        mockMvc.perform(post("/internal/users")
                        .header(InternalTokenInterceptor.HEADER, INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content("""
                                {"email": "pepito.perez@konradlorenz.edu.co", "firstName": "Pepito",
                                 "lastName": "Perez", "roles": ["ROLE_PROFESSOR", "ROLE_MODERATION"]}"""))
                .andExpect(status().isOk());

        assertThat(outbox()).extracting(OutboxMessage::type)
                .containsExactlyInAnyOrder("ROLE_CHANGED", "PERMISSIONS_CHANGED");
    }

    @Test
    @DisplayName("a newer notice of the same type replaces the one still waiting: only the current role is told")
    void aNewerNoticeReplacesTheWaitingOne() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        save(professor("p-9", "otra.persona@konradlorenz.edu.co", "Otra", "Persona"));
        changeRoles("p-9", "ROLE_STAFF");
        changeRoles("p-1", "ROLE_STAFF");
        String first = outboxOfUser("p-1", "ROLE_CHANGED").id();
        ANSWER.set(503);
        makeDue(first);
        assertThat(dispatcher.runOnce()).isZero(); // the first one fails and waits

        changeRoles("p-1", "ROLE_STUDENT");

        assertThat(outbox().stream().filter(m -> m.userId().equals("p-1"))).hasSize(1);
        OutboxMessage current = outboxOfUser("p-1", "ROLE_CHANGED");
        assertThat(current.id()).isNotEqualTo(first);
        assertThat(current.body()).contains("Estudiante");
        assertThat(outbox().stream().filter(m -> m.userId().equals("p-9"))).hasSize(1); // somebody else's stays
    }

    @Test
    @DisplayName("a message replaced or removed while an attempt fails does not come back")
    void aFailedAttemptDoesNotResurrectAMessage() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_STAFF");
        String id = outbox().get(0).id();
        ANSWER.set(503);
        DURING_ATTEMPT = () -> mongoTemplate.remove(
                org.springframework.data.mongodb.core.query.Query.query(
                        org.springframework.data.mongodb.core.query.Criteria.where("_id").is(id)),
                OutboxMessage.class);

        assertThat(dispatcher.runOnce()).isZero();

        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("a message removed while the service answers 400 is not recreated as DEAD")
    void aRefusalDoesNotResurrectAMessage() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));
        changeRoles("p-1", "ROLE_STAFF");
        String id = outbox().get(0).id();
        ANSWER.set(400);
        DURING_ATTEMPT = () -> mongoTemplate.remove(
                org.springframework.data.mongodb.core.query.Query.query(
                        org.springframework.data.mongodb.core.query.Criteria.where("_id").is(id)),
                OutboxMessage.class);

        assertThat(dispatcher.runOnce()).isZero();

        assertThat(outbox()).isEmpty();
    }

    private OutboxMessage outboxOfUser(String userId, String type) {
        return mongoTemplate.findOne(org.springframework.data.mongodb.core.query.Query.query(
                org.springframework.data.mongodb.core.query.Criteria.where("userId").is(userId)
                        .and("type").is(type)), OutboxMessage.class);
    }

    private void makeDue(String id) {
        mongoTemplate.updateFirst(
                org.springframework.data.mongodb.core.query.Query.query(
                        org.springframework.data.mongodb.core.query.Criteria.where("_id").is(id)),
                new org.springframework.data.mongodb.core.query.Update()
                        .set("nextAttemptAt", Instant.now().minus(1, ChronoUnit.MINUTES)),
                OutboxMessage.class);
    }
}
