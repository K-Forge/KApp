package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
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

class ClaimCancelAndListTest extends AbstractLostAndFoundTest {

    private static final String FINDER = "finder-0000-4000-8000-000000000001";
    private static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void item(String id, ItemStatus status) {
        Instant at = Instant.parse("2026-12-20T12:00:00Z");
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero del finder", "EC", "Edificio Central", "P2", "Piso 2",
                null, null, at, "2026-12-20", status, FINDER, "finder@konradlorenz.edu.co", at));
        mongoTemplate.getCollection("items").updateOne(new Document("_id", id),
                new Document("$set", new Document("claimsSent", 1)));
    }

    private void claim(String id, String itemId, String who, String status, Integer slot, int minute) {
        Date at = Date.from(Instant.parse("2026-12-21T10:00:00Z").plusSeconds(60L * minute));
        Document d = new Document("_id", id).append("itemId", itemId).append("claimantId", who)
                .append("claimantEmail", who + "@konradlorenz.edu.co").append("description", WORDS)
                .append("status", status).append("attempt", 1).append("createdAt", at).append("updatedAt", at);
        if (slot != null) {
            d.append("slot", slot);
        }
        mongoTemplate.getCollection("claims").insertOne(d);
    }

    private MvcResult cancel(String claimId, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(post("/api/lost-and-found/me/claims/" + claimId + "/cancel").with(who)).andReturn();
    }

    private MvcResult mine(String query, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(get("/api/lost-and-found/me/claims" + query).with(who)).andReturn();
    }

    private long count(String collection) {
        return mongoTemplate.getCollection(collection).countDocuments();
    }

    @Test
    void cancellingAPendingClaimFreesTheSlotAndLeavesOneEvent() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1, 0);

        MvcResult result = cancel("c-1", student(ANA));

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("CANCELLED");
        Document stored = mongoTemplate.getCollection("claims").find(new Document("_id", "c-1")).first();
        assertThat(stored.getString("status")).isEqualTo("CANCELLED");
        assertThat(stored.containsKey("slot")).isFalse();
        Document event = mongoTemplate.getCollection("itemEvents").find().first();
        assertThat(event.getString("type")).isEqualTo("CLAIM_CANCELLED");
        assertThat(event.getString("claimId")).isEqualTo("c-1");
        assertThat(count("itemEvents")).isEqualTo(1);
        Document item = mongoTemplate.getCollection("items").find(new Document("_id", "it-1")).first();
        assertThat(item.getString("status")).isEqualTo("IN_STORAGE");
        assertThat(item.getInteger("claimsSent")).as("the counter survives").isEqualTo(1);
    }

    @Test
    void cancellingAConfirmedClaimReturnsTheObjectToStorageAndVoidsItsDeliveryCode() throws Exception {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", ANA, "CONFIRMED", 1, 0);
        mongoTemplate.getCollection("codes").insertOne(new Document("_id", "k-1").append("kind", "DELIVERY")
                .append("hash", "h").append("subject", "c-1").append("issuedBy", ANA)
                .append("issuedAt", new Date()).append("expiresAt", new Date(System.currentTimeMillis() + 600_000)));

        assertThat(cancel("c-1", student(ANA)).getResponse().getStatus()).isEqualTo(200);

        Document item = mongoTemplate.getCollection("items").find(new Document("_id", "it-1")).first();
        assertThat(item.getString("status")).isEqualTo("IN_STORAGE");
        assertThat(item.getInteger("claimsSent")).isEqualTo(1);
        Document code = mongoTemplate.getCollection("codes").find(new Document("_id", "k-1")).first();
        assertThat(code.get("usedAt")).as("the delivery code no longer works").isNotNull();
        assertThat(count("itemEvents")).isEqualTo(1);
    }

    @Test
    void anotherPersonsClaimIsTheSame404AsOneThatDoesNotExist() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1, 0);

        MvcResult theirs = cancel("c-1", student(LUIS));
        MvcResult nobody = cancel("nope", student(LUIS));

        assertThat(theirs.getResponse().getStatus()).isEqualTo(404);
        assertThat(nobody.getResponse().getStatus()).isEqualTo(404);
        JsonNode a = read(theirs.getResponse().getContentAsString());
        JsonNode b = read(nobody.getResponse().getContentAsString());
        List<String> fieldsA = new ArrayList<>();
        List<String> fieldsB = new ArrayList<>();
        a.fieldNames().forEachRemaining(fieldsA::add);
        b.fieldNames().forEachRemaining(fieldsB::add);
        assertThat(fieldsA).as("the same fields: an extra one would say the claim exists").isEqualTo(fieldsB);
        assertThat(a.get("status")).isEqualTo(b.get("status"));
        assertThat(a.get("error")).isEqualTo(b.get("error"));
        assertThat(a.get("message")).isEqualTo(b.get("message"));
        assertThat(mongoTemplate.getCollection("claims").find().first().getString("status")).isEqualTo("PENDING");
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void aClaimAlreadyFinalIs409AndWritesNothing() throws Exception {
        for (String status : List.of("REJECTED", "CANCELLED", "COMPLETED")) {
            item("it-" + status, ItemStatus.IN_STORAGE);
            claim("c-" + status, "it-" + status, ANA, status, null, 0);
            assertThat(cancel("c-" + status, student(ANA)).getResponse().getStatus()).as(status).isEqualTo(409);
        }
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void simultaneousCancellationsLeaveOneEvent() throws Exception {
        for (int round = 0; round < 4; round++) {
            cleanData();
            item("it-1", ItemStatus.RESERVED);
            claim("c-1", "it-1", ANA, "CONFIRMED", 1, 0);
            List<Callable<Integer>> calls = new ArrayList<>();
            for (int i = 0; i < 4; i++) {
                calls.add(() -> cancel("c-1", student(ANA)).getResponse().getStatus());
            }
            List<Integer> statuses = runTogether(calls);

            assertThat(statuses.stream().filter(s -> s == 200)).as("round " + round).hasSize(1);
            assertThat(statuses.stream().filter(s -> s == 409)).hasSize(3);
            assertThat(count("itemEvents")).isEqualTo(1);
            Document item = mongoTemplate.getCollection("items").find(new Document("_id", "it-1")).first();
            assertThat(item.getString("status")).isEqualTo("IN_STORAGE");
        }
    }

    @Test
    void myClaimsAreMineNewestFirstAndNeverShowWordsOrReasons() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        item("it-2", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1, 0);
        claim("c-2", "it-2", ANA, "REJECTED", null, 5);
        claim("c-3", "it-1", LUIS, "PENDING", 1, 9);

        MvcResult result = mine("", student(ANA));

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        String text = result.getResponse().getContentAsString();
        JsonNode items = read(text).get("items");
        assertThat(items).hasSize(2);
        assertThat(items.get(0).get("id").asText()).isEqualTo("c-2");
        assertThat(items.get(0).get("status").asText()).isEqualTo("REJECTED");
        assertThat(items.get(1).get("id").asText()).isEqualTo("c-1");
        assertThat(text).doesNotContain("muñeco", "description", "reason", "@", "finder", LUIS);
    }

    @Test
    void myClaimsPageWithACursorWithoutRepeatsAndTheCursorIsTiedToTheFilter() throws Exception {
        for (int i = 0; i < 5; i++) {
            item("it-" + i, ItemStatus.IN_STORAGE);
            claim("c-" + i, "it-" + i, ANA, "PENDING", null, i);
        }
        List<String> seen = new ArrayList<>();
        String cursor = null;
        for (int page = 0; page < 3; page++) {
            JsonNode body = read(mine("?limit=2" + (cursor == null ? "" : "&cursor=" + cursor), student(ANA))
                    .getResponse().getContentAsString());
            body.get("items").forEach(n -> seen.add(n.get("id").asText()));
            cursor = body.get("nextCursor").isNull() ? null : body.get("nextCursor").asText();
        }
        assertThat(seen).containsExactly("c-4", "c-3", "c-2", "c-1", "c-0");
        assertThat(cursor).isNull();

        String fromItems = read(mockMvc.perform(get("/api/lost-and-found/items?limit=1").with(student(ANA)))
                .andReturn().getResponse().getContentAsString()).path("nextCursor").asText();
        assertThat(fromItems).as("the items list has a cursor to borrow").isNotEmpty();
        assertThat(mine("?cursor=" + fromItems, student(ANA)).getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void onlyTheCommunityHasClaims() throws Exception {
        assertThat(mine("", caller(ANA, "ROLE_RECEPTION")).getResponse().getStatus()).isEqualTo(403);
        assertThat(cancel("c-1", caller(ANA, "ROLE_RECEPTION")).getResponse().getStatus()).isEqualTo(403);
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
