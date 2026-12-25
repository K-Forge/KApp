package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

@ExtendWith(OutputCaptureExtension.class)
class ReceptionDecisionsTest extends AbstractLostAndFoundTest {

    private static final String FINDER = "finder-0000-4000-8000-000000000001";
    private static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";
    private static final String REASON = "{\"reason\":\"Dice azul y el objeto es negro.\"}";
    private static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void item(String id, ItemStatus status) {
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero del finder", "EC", "Edificio Central", "P2", "Piso 2",
                null, null, T0, "2026-12-20", status, FINDER, "finder@konradlorenz.edu.co", T0));
        mongoTemplate.getCollection("items").updateOne(new Document("_id", id),
                new Document("$set", new Document("claimsSent", 1)));
    }

    private void claim(String id, String itemId, String who, String status, Integer slot) {
        Date at = Date.from(T0.plusSeconds(3600));
        Document d = new Document("_id", id).append("itemId", itemId).append("claimantId", who)
                .append("claimantEmail", who + "@konradlorenz.edu.co").append("description", WORDS)
                .append("status", status).append("attempt", 1).append("createdAt", at).append("updatedAt", at);
        if (slot != null) {
            d.append("slot", slot);
        }
        mongoTemplate.getCollection("claims").insertOne(d);
    }

    private MvcResult act(String claimId, String action, String body, RequestPostProcessor who) throws Exception {
        var request = post("/api/lost-and-found/reception/claims/" + claimId + "/" + action).with(who);
        if (body != null) {
            request = request.contentType(MediaType.APPLICATION_JSON).content(body);
        }
        return mockMvc.perform(request).andReturn();
    }

    private int confirm(String claimId, RequestPostProcessor who) throws Exception {
        return act(claimId, "confirm", null, who).getResponse().getStatus();
    }

    private Document one(String collection, String id) {
        return mongoTemplate.getCollection(collection).find(new Document("_id", id)).first();
    }

    private long events(String type) {
        return mongoTemplate.getCollection("itemEvents").countDocuments(new Document("type", type));
    }

    private long count(String collection) {
        return mongoTemplate.getCollection(collection).countDocuments();
    }

    @Test
    void confirmingReservesTheObjectAndLeavesOneEventWithWhoDidIt(CapturedOutput output) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);

        MvcResult result = act("c-1", "confirm", null, reception());

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("CONFIRMED");
        assertThat(body.get("item").get("status").asText()).isEqualTo("RESERVED");
        assertThat(body.get("item").get("pendingClaims").asInt()).isEqualTo(1);
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("CONFIRMED");
        assertThat(one("claims", "c-1").getInteger("slot")).as("a confirmed claim still holds its place").isEqualTo(1);
        assertThat(one("items", "it-1").getString("status")).isEqualTo("RESERVED");
        assertThat(one("items", "it-1").getInteger("claimsSent")).isEqualTo(1);
        Document event = mongoTemplate.getCollection("itemEvents").find().first();
        assertThat(count("itemEvents")).isEqualTo(1);
        assertThat(event.getString("type")).isEqualTo("CLAIM_CONFIRMED");
        assertThat(event.getString("actorId")).isNotEqualTo(ANA);
        assertThat(event.getString("claimId")).isEqualTo("c-1");
        assertThat(output.getAll()).doesNotContain("muñeco", "finder@konradlorenz", "Llavero del finder");
    }

    @Test
    void aSecondConfirmationOnTheSameObjectIs409AndChangesNothing() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);

        assertThat(confirm("c-2", reception())).isEqualTo(409);

        assertThat(one("claims", "c-2").getString("status")).isEqualTo("PENDING");
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void twoReceptionistsConfirmingDifferentClaimsOnOneObjectAtTheSameTimeLeaveOne() throws Exception {
        for (int round = 0; round < 4; round++) {
            cleanData();
            item("it-1", ItemStatus.IN_STORAGE);
            claim("c-1", "it-1", ANA, "PENDING", 1);
            claim("c-2", "it-1", LUIS, "PENDING", 1);
            List<Callable<Integer>> calls = List.of(() -> confirm("c-1", reception()), () -> confirm("c-2", reception()));

            List<Integer> statuses = runTogether(calls);

            assertThat(statuses).as("round " + round).containsExactlyInAnyOrder(200, 409);
            assertThat(mongoTemplate.getCollection("claims").countDocuments(new Document("status", "CONFIRMED"))).isEqualTo(1);
            assertThat(one("items", "it-1").getString("status")).isEqualTo("RESERVED");
            assertThat(events("CLAIM_CONFIRMED")).isEqualTo(1);
        }
    }

    @Test
    void confirmingAndCancellingTheSameClaimTogetherLeavesTheObjectCoherentWhicheverOrder() throws Exception {
        for (int round = 0; round < 6; round++) {
            cleanData();
            item("it-1", ItemStatus.IN_STORAGE);
            claim("c-1", "it-1", ANA, "PENDING", 1);
            List<Callable<Integer>> calls = List.of(() -> confirm("c-1", reception()),
                    () -> mockMvc.perform(post("/api/lost-and-found/me/claims/c-1/cancel").with(student(ANA)))
                            .andReturn().getResponse().getStatus());

            List<Integer> statuses = runTogether(calls);

            // Cancelling never loses to a confirmation: whichever order, the claim ends cancelled and the object in
            // storage; the confirmation either came first (and was undone) or found the claim already cancelled (409).
            assertThat(statuses.get(1)).as("round " + round + " " + statuses).isEqualTo(200);
            assertThat(statuses.get(0)).isIn(200, 409);
            assertThat(one("claims", "c-1").getString("status")).isEqualTo("CANCELLED");
            assertThat(one("claims", "c-1").containsKey("slot")).isFalse();
            assertThat(one("items", "it-1").getString("status")).isEqualTo("IN_STORAGE");
            assertThat(count("itemEvents")).as("one event per successful action").isEqualTo(statuses.stream().filter(s -> s == 200).count());
        }
    }

    @Test
    void rejectingKeepsTheReasonForReceptionAndNeverShowsItToTheOwner() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);

        MvcResult result = act("c-1", "reject", "{\"reason\":\"  Dice azul y el objeto es negro.  \"}", reception());

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("REJECTED");
        assertThat(body.get("rejectionReason").asText()).isEqualTo("Dice azul y el objeto es negro.");
        assertThat(one("claims", "c-1").containsKey("slot")).isFalse();
        assertThat(one("items", "it-1").getString("status")).isEqualTo("IN_STORAGE");
        assertThat(events("CLAIM_REJECTED")).isEqualTo(1);
        assertThat(mongoTemplate.getCollection("itemEvents").find().first().getString("reason"))
                .isEqualTo("Dice azul y el objeto es negro.");

        String mine = mockMvc.perform(get("/api/lost-and-found/me/claims").with(student(ANA))).andReturn()
                .getResponse().getContentAsString();
        assertThat(read(mine).get("items").get(0).get("status").asText()).isEqualTo("REJECTED");
        assertThat(mine).doesNotContain("rejectionReason", "reason", "azul", "negro");
        String cancel = mockMvc.perform(post("/api/lost-and-found/me/claims/c-1/cancel").with(student(ANA))).andReturn()
                .getResponse().getContentAsString();
        assertThat(cancel).doesNotContain("reason", "negro");
    }

    @Test
    void releasingReturnsTheObjectVoidsTheCodeAndLeavesTheOtherPendingClaimsInTheQueue() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);
        mongoTemplate.getCollection("codes").insertOne(new Document("_id", "k-1").append("kind", "DELIVERY")
                .append("hash", "h").append("subject", "c-1").append("issuedBy", ANA).append("issuedAt", new Date())
                .append("expiresAt", new Date(System.currentTimeMillis() + 600_000)));

        MvcResult result = act("c-1", "release", REASON, reception());

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("CANCELLED");
        assertThat(body.get("rejectionReason").isNull()).isTrue();
        assertThat(body.get("item").get("pendingClaims").asInt()).isEqualTo(1);
        assertThat(one("items", "it-1").getString("status")).isEqualTo("IN_STORAGE");
        assertThat(one("items", "it-1").getInteger("claimsSent")).isEqualTo(1);
        assertThat(one("claims", "c-1").containsKey("slot")).isFalse();
        assertThat(one("codes", "k-1").get("usedAt")).isNotNull();
        assertThat(one("claims", "c-2").getString("status")).isEqualTo("PENDING");
        assertThat(events("CLAIM_RELEASED")).isEqualTo(1);
        String queue = mockMvc.perform(get("/api/lost-and-found/reception/claims").with(reception())).andReturn()
                .getResponse().getContentAsString();
        assertThat(read(queue).get("items").get(0).get("id").asText()).isEqualTo("c-2");
    }

    @Test
    void nobodyDecidesOnTheirOwnClaim() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        item("it-2", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        claim("c-2", "it-2", ANA, "CONFIRMED", 2);

        assertThat(confirm("c-1", caller(ANA, "ROLE_STAFF", "ROLE_RECEPTION"))).isEqualTo(409);
        assertThat(act("c-1", "reject", REASON, caller(ANA, "ROLE_STAFF", "ROLE_RECEPTION")).getResponse().getStatus()).isEqualTo(409);
        assertThat(act("c-2", "release", REASON, caller(ANA, "ROLE_STAFF", "ROLE_RECEPTION")).getResponse().getStatus()).isEqualTo(409);

        assertThat(one("claims", "c-1").getString("status")).isEqualTo("PENDING");
        assertThat(one("claims", "c-2").getString("status")).isEqualTo("CONFIRMED");
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void everythingElseIs409AndAnUnknownClaimIs404() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-pending", "it-1", ANA, "PENDING", null);
        claim("c-rejected", "it-1", LUIS, "REJECTED", null);

        assertThat(act("c-pending", "release", REASON, reception()).getResponse().getStatus()).as("release a pending").isEqualTo(409);
        assertThat(confirm("c-rejected", reception())).isEqualTo(409);
        assertThat(act("c-rejected", "reject", REASON, reception()).getResponse().getStatus()).isEqualTo(409);
        assertThat(confirm("nope", reception())).isEqualTo(404);
        assertThat(act("nope", "reject", REASON, reception()).getResponse().getStatus()).isEqualTo(404);
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void aShortReasonOrNoneIs400AndChangesNothing() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        for (String body : List.of("{}", "{\"reason\":\"   \"}", "{\"reason\":\"    a    \"}", "{\"reason\":\"" + "x".repeat(301) + "\"}")) {
            assertThat(act("c-1", "reject", body, reception()).getResponse().getStatus()).as(body).isEqualTo(400);
        }
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("PENDING");
        assertThat(count("itemEvents")).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_ADMIN", "ROLE_GUEST"})
    void onlyReceptionDecides(String role) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        assertThat(act("c-1", "confirm", null, caller(LUIS, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(act("c-1", "reject", REASON, caller(LUIS, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(act("c-1", "release", REASON, caller(LUIS, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("PENDING");
    }

    private List<Integer> runTogether(List<Callable<Integer>> calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.size());
        try {
            CountDownLatch ready = new CountDownLatch(calls.size());
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> futures = new ArrayList<>();
            for (Callable<Integer> call : calls) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    return call.call();
                }));
            }
            ready.await();
            go.countDown();
            List<Integer> out = new ArrayList<>();
            for (Future<Integer> f : futures) {
                out.add(f.get());
            }
            return out;
        } finally {
            pool.shutdownNow();
        }
    }
}
