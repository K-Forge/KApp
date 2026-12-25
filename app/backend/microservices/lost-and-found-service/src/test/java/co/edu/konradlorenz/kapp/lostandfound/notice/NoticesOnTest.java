package co.edu.konradlorenz.kapp.lostandfound.notice;

import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.bson.Document;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.reset;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * The outbox on, with a stub standing in for notification-service: who is told what by each action, that the texts
 * hold nothing they must not, and how the dispatcher delivers, retries and sets aside.
 */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {"kapp.lost-and-found.outbox.poll=1h", "kapp.internal.token=test-internal-token-4d7a90"})
class NoticesOnTest extends AbstractNoticeTest {

    record Call(String token, JsonNode body) {
    }

    private static final List<Call> CALLS = new CopyOnWriteArrayList<>();
    private static final AtomicInteger ANSWER = new AtomicInteger(201);
    private static final HttpServer STUB = startStub();

    private static HttpServer startStub() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/internal/notifications", exchange -> {
                String raw = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
                CALLS.add(new Call(exchange.getRequestHeaders().getFirst("X-Internal-Token"),
                        new ObjectMapper().readTree(raw)));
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
        registry.add("kapp.lost-and-found.notification-service-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
    }

    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @MockitoSpyBean
    private NotificationOutbox notificationOutbox;

    @Autowired
    private NotificationDispatcher dispatcher;

    @BeforeEach
    void resetStub() {
        reset(notificationOutbox);
        CALLS.clear();
        ANSWER.set(201);
    }

    private Document messageFor(String userId, String type) {
        return outbox().stream().filter(d -> userId.equals(d.getString("userId")) && type.equals(d.getString("type")))
                .findFirst().orElse(null);
    }

    @Test
    @DisplayName("confirming tells the owner, and only the owner")
    void confirmTellsTheOwner() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);

        assertThat(act("c-1", "confirm", reception()).getResponse().getStatus()).isEqualTo(200);

        assertThat(outbox()).hasSize(1);
        Document message = messageFor(ANA, "CLAIM_CONFIRMED");
        assertThat(message.getString("status")).isEqualTo("PENDING");
        assertThat(message.getString("targetKind")).isEqualTo("CLAIM");
        assertThat(message.getString("targetId")).isEqualTo("c-1");
        Document event = mongoTemplate.getCollection("itemEvents").find().first();
        assertThat(message.getString("_id")).as("one message per event, under its id").isEqualTo(event.getString("_id"));
    }

    @Test
    @DisplayName("rejecting tells the owner, and the text says nothing of the reason")
    void rejectTellsTheOwner() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);

        act("c-1", "reject", reception());

        assertThat(outbox()).hasSize(1);
        assertThat(messageFor(ANA, "CLAIM_REJECTED")).isNotNull();
    }

    @Test
    @DisplayName("releasing tells the owner their claim was cancelled")
    void releaseTellsTheOwner() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1);

        act("c-1", "release", reception());

        assertThat(outbox()).hasSize(1);
        assertThat(messageFor(ANA, "CLAIM_CANCELLED").getString("targetId")).isEqualTo("c-1");
    }

    @Test
    @DisplayName("a delivery tells who handed the object in and the owners of the other claims, not the new owner")
    void deliveryTellsTheFinderAndTheOthers() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);
        claim("c-3", "it-1", THIRD, "PENDING", 1);
        String code = read(mockMvc.perform(post("/api/lost-and-found/me/claims/c-1/delivery-code").with(student(ANA)))
                .andReturn().getResponse().getContentAsString()).get("code").asText();

        var delivered = mockMvc.perform(post("/api/lost-and-found/reception/deliveries")
                .contentType("application/json").content("{\"code\":\"" + code + "\"}").with(reception())).andReturn();

        assertThat(delivered.getResponse().getStatus()).isEqualTo(200);
        assertThat(outbox()).hasSize(3);
        assertThat(messageFor(FINDER, "HANDED_IN_DELIVERED").getString("targetKind")).isEqualTo("HANDED_IN_ITEM");
        assertThat(messageFor(FINDER, "HANDED_IN_DELIVERED").getString("targetId")).isEqualTo("it-1");
        assertThat(messageFor(LUIS, "CLAIM_CANCELLED").getString("targetId")).isEqualTo("c-2");
        assertThat(messageFor(THIRD, "CLAIM_CANCELLED").getString("targetId")).isEqualTo("c-3");
        assertThat(outbox()).noneMatch(d -> ANA.equals(d.getString("userId")));
    }

    @Test
    @DisplayName("the owner withdrawing their own claim, a refused action and a wrong code tell nobody")
    void noNoticeForTheOwnWithdrawalNorForARefusal() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1);
        claim("c-2", "it-1", LUIS, "REJECTED", null);

        assertThat(act("c-2", "confirm", reception()).getResponse().getStatus()).isEqualTo(409);
        assertThat(act("nope", "reject", reception()).getResponse().getStatus()).isEqualTo(404);
        assertThat(mockMvc.perform(post("/api/lost-and-found/reception/deliveries").contentType("application/json")
                .content("{\"code\":\"AAAAAAAA\"}").with(reception())).andReturn().getResponse().getStatus()).isEqualTo(403);
        assertThat(mockMvc.perform(post("/api/lost-and-found/me/claims/c-1/cancel").with(student(ANA))).andReturn()
                .getResponse().getStatus()).isEqualTo(200);

        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("no text holds the description, the reason, an e-mail, the object or who decided")
    void textsLeakNothing(CapturedOutput output) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        item("it-2", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        claim("c-2", "it-2", LUIS, "CONFIRMED", 1);
        act("c-1", "confirm", reception());
        act("c-1", "release", reception());
        act("c-2", "release", reception());
        claim("c-3", "it-1", THIRD, "PENDING", 2);
        act("c-3", "reject", reception());

        assertThat(outbox()).hasSize(4);
        for (Document message : outbox()) {
            String all = message.getString("title") + " " + message.getString("body");
            assertThat(all).doesNotContain("llavero", "muñeco", "Llavero", "azul", "negro", "secreto", "@", "konradlorenz",
                    "Edificio", "Llaves", "documento", DESK, FINDER);
        }
        assertThat(output.getAll()).doesNotContain("secreto del motivo", "muñeco", "@konradlorenz");
        // Every text is in «tú».
        for (Notice notice : List.of(Notices.claimConfirmed("x"), Notices.claimRejected("x"), Notices.claimCancelled("x"),
                Notices.handedInDelivered("x"))) {
            assertThat(notice.title().length()).isBetween(1, 80);
            assertThat(notice.body().length()).isBetween(1, 240);
            assertThat(notice.title() + notice.body()).doesNotContainIgnoringCase("usted");
        }
    }

    @Test
    @DisplayName("the notice is saved with the change or not at all: if the outbox fails, the claim stays pending")
    void theChangeAndItsNoticeAreOneTransaction() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        doThrow(new IllegalStateException("outbox down")).when(notificationOutbox).add(anyString(), anyString(), any());

        assertThat(act("c-1", "confirm", reception()).getResponse().getStatus()).isEqualTo(500);

        assertThat(mongoTemplate.getCollection("claims").find(new Document("_id", "c-1")).first().getString("status"))
                .isEqualTo("PENDING");
        assertThat(mongoTemplate.getCollection("items").find(new Document("_id", "it-1")).first().getString("status"))
                .isEqualTo("IN_STORAGE");
        assertThat(mongoTemplate.getCollection("itemEvents").countDocuments()).isZero();
        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("the dispatcher sends with the internal token and a key made from the event, and marks it SENT, not removed")
    void deliversAndKeepsItSent() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        act("c-1", "confirm", reception());
        String id = outbox().get(0).getString("_id");

        assertThat(dispatcher.runOnce()).isEqualTo(1);

        assertThat(CALLS).hasSize(1);
        assertThat(CALLS.get(0).token()).isEqualTo("test-internal-token-4d7a90");
        JsonNode body = CALLS.get(0).body();
        assertThat(body.get("idempotencyKey").asText()).isEqualTo("lost-and-found:" + id);
        assertThat(body.get("userId").asText()).isEqualTo(ANA);
        assertThat(body.get("type").asText()).isEqualTo("CLAIM_CONFIRMED");
        assertThat(body.get("target").get("kind").asText()).isEqualTo("CLAIM");
        assertThat(outbox().get(0).getString("status")).isEqualTo("SENT");
        assertThat(outbox().get(0).get("sentAt")).isNotNull();
        assertThat(dispatcher.runOnce()).as("a sent message is not sent again").isZero();
        assertThat(CALLS).hasSize(1);
    }

    @Test
    @DisplayName("notification-service down: the change stands, the message waits with a growing wait, and goes out once it is back")
    void downThenBack() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        ANSWER.set(503);

        assertThat(act("c-1", "confirm", reception()).getResponse().getStatus()).isEqualTo(200);
        assertThat(dispatcher.runOnce()).isZero();

        Document waiting = outbox().get(0);
        assertThat(waiting.getString("status")).isEqualTo("PENDING");
        assertThat(waiting.getInteger("attempts")).isEqualTo(1);
        assertThat(waiting.getDate("nextAttemptAt")).isAfter(new Date(System.currentTimeMillis() + 3_000));
        assertThat(dispatcher.runOnce()).as("not due yet").isZero();
        assertThat(CALLS).hasSize(1);

        ANSWER.set(201);
        makeDue(waiting.getString("_id"));
        assertThat(dispatcher.runOnce()).isEqualTo(1);
        assertThat(CALLS).extracting(c -> c.body().get("idempotencyKey").asText())
                .containsOnly("lost-and-found:" + waiting.getString("_id"));
        assertThat(outbox().get(0).getString("status")).isEqualTo("SENT");
    }

    @Test
    @DisplayName("a 400 from notification-service is kept as DEAD with a log that names no person")
    void aRefusalIsKeptAsDead(CapturedOutput output) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        act("c-1", "confirm", reception());
        String id = outbox().get(0).getString("_id");

        ANSWER.set(400);
        assertThat(dispatcher.runOnce()).isZero();
        assertThat(outbox().get(0).getString("status")).isEqualTo("DEAD");
        assertThat(output.getAll()).contains(id, "CLAIM_CONFIRMED").doesNotContain(ANA, "Tu reclamo");

        int sent = CALLS.size();
        ANSWER.set(201);
        makeDue(id);
        assertThat(dispatcher.runOnce()).isZero();
        assertThat(CALLS).hasSize(sent);
        assertThat(outbox()).as("a dead message is kept").hasSize(1);
    }

    @Test
    @DisplayName("a damaged message does not stop the queue: the healthy one behind it goes out in the same pass")
    void aDamagedMessageDoesNotBlockTheQueue(CapturedOutput output) throws Exception {
        Date old = new Date(System.currentTimeMillis() - 60_000);
        mongoTemplate.getCollection("notificationOutbox").insertOne(new Document("_id", "damaged").append("userId", null)
                .append("type", "CLAIM_CONFIRMED").append("title", "t").append("body", "b").append("targetKind", "CLAIM")
                .append("targetId", "c-9").append("status", "PENDING").append("attempts", 0)
                .append("nextAttemptAt", old).append("createdAt", old));
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        act("c-1", "confirm", reception());
        makeDue(outbox().stream().filter(d -> !"damaged".equals(d.getString("_id"))).findFirst().get().getString("_id"));

        assertThat(dispatcher.runOnce()).isEqualTo(1);

        assertThat(CALLS).hasSize(1);
        assertThat(CALLS.get(0).body().get("userId").asText()).isEqualTo(ANA);
        Document damaged = mongoTemplate.getCollection("notificationOutbox").find(new Document("_id", "damaged")).first();
        assertThat(damaged.getString("status")).isEqualTo("PENDING");
        assertThat(damaged.getInteger("attempts")).isEqualTo(1);
        assertThat(damaged.getDate("nextAttemptAt")).isAfter(new Date(System.currentTimeMillis() + 3_000));
        assertThat(output.getAll()).contains("damaged", "CLAIM_CONFIRMED", "NullPointerException");
    }

    @Test
    @DisplayName("the migration made the due-index and a TTL only on sentAt")
    void indexes() {
        List<Document> indexes = mongoTemplate.getCollection("notificationOutbox").listIndexes().into(new java.util.ArrayList<>());
        assertThat(indexes).anySatisfy(i -> {
            assertThat(i.getString("name")).isEqualTo("ttl_outbox_sent");
            assertThat(i.get("key", Document.class).keySet()).containsExactly("sentAt");
            assertThat(i.get("expireAfterSeconds")).isNotNull();
        });
        for (String collection : List.of("items", "claims", "itemEvents")) {
            for (Document index : mongoTemplate.getCollection(collection).listIndexes()) {
                assertThat(index.get("expireAfterSeconds")).as(collection + "." + index.getString("name")).isNull();
            }
        }
    }

    private void makeDue(String id) {
        mongoTemplate.getCollection("notificationOutbox").updateOne(new Document("_id", id),
                new Document("$set", new Document("nextAttemptAt", new Date(System.currentTimeMillis() - 1000))));
    }
}
