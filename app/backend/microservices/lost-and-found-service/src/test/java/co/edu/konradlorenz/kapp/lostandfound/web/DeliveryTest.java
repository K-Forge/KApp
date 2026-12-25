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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

@ExtendWith(OutputCaptureExtension.class)
class DeliveryTest extends AbstractLostAndFoundTest {

    private static final String FINDER = "finder-0000-4000-8000-000000000001";
    private static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";
    private static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");
    private static final String WRONG = "AAAAAAAA";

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

    /** A reserved object with a confirmed claim by {@code owner}. */
    private void reserved(String owner) {
        item("it-1", ItemStatus.RESERVED);
        claim("c-1", "it-1", owner, "CONFIRMED", 1);
    }

    private MvcResult askCode(String claimId, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(post("/api/lost-and-found/me/claims/" + claimId + "/delivery-code").with(who)).andReturn();
    }

    private String code(String claimId, RequestPostProcessor who) throws Exception {
        MvcResult result = askCode(claimId, who);
        assertThat(result.getResponse().getStatus()).isEqualTo(201);
        return read(result.getResponse().getContentAsString()).get("code").asText();
    }

    private MvcResult deliver(String code, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(post("/api/lost-and-found/reception/deliveries")
                .contentType(MediaType.APPLICATION_JSON).content("{\"code\":\"" + code + "\"}").with(who)).andReturn();
    }

    private int deliverStatus(String code, RequestPostProcessor who) throws Exception {
        return deliver(code, who).getResponse().getStatus();
    }

    private Document one(String collection, String id) {
        return mongoTemplate.getCollection(collection).find(new Document("_id", id)).first();
    }

    private long count(String collection, Document filter) {
        return mongoTemplate.getCollection(collection).countDocuments(filter);
    }

    @Test
    void theOwnerOfAConfirmedClaimGetsACodeKeptOnlyAsAHash(CapturedOutput output) throws Exception {
        reserved(ANA);

        MvcResult result = askCode("c-1", student(ANA));

        assertThat(result.getResponse().getStatus()).isEqualTo(201);
        JsonNode body = read(result.getResponse().getContentAsString());
        String code = body.get("code").asText();
        assertThat(code).matches("^[A-HJ-KM-NP-Z2-9]{8}$");
        assertThat(body.get("expiresAt").asText()).isNotBlank();
        Document stored = mongoTemplate.getCollection("codes").find().first();
        assertThat(stored.toJson()).doesNotContain(code);
        assertThat(stored.getString("subject")).isEqualTo("c-1");
        assertThat(count("itemEvents", new Document("type", "DELIVERY_CODE_ISSUED"))).isEqualTo(1);
        assertThat(output.getAll()).doesNotContain(code);
    }

    @Test
    void aNewCodeVoidsTheOldOne() throws Exception {
        reserved(ANA);
        String first = code("c-1", student(ANA));
        String second = code("c-1", student(ANA));

        assertThat(deliverStatus(first, reception())).as("the old code").isEqualTo(403);
        assertThat(deliverStatus(second, reception())).isEqualTo(200);
    }

    @Test
    void aClaimThatIsNotConfirmedIs409AndSomeoneElsesIs404() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        reservedSecond();

        assertThat(askCode("c-1", student(ANA)).getResponse().getStatus()).isEqualTo(409);
        MvcResult other = askCode("c-2", student(LUIS));
        MvcResult nobody = askCode("nope", student(LUIS));
        assertThat(other.getResponse().getStatus()).isEqualTo(404);
        assertThat(nobody.getResponse().getStatus()).isEqualTo(404);
        assertThat(read(other.getResponse().getContentAsString()).get("message"))
                .isEqualTo(read(nobody.getResponse().getContentAsString()).get("message"));
        assertThat(count("codes", new Document())).isZero();
        assertThat(count("itemEvents", new Document())).isZero();
    }

    private void reservedSecond() {
        item("it-2", ItemStatus.RESERVED);
        claim("c-2", "it-2", ANA, "CONFIRMED", 2);
    }

    @Test
    void deliveringClosesEverythingAndCancelsTheOtherPendingClaims(CapturedOutput output) throws Exception {
        reserved(ANA);
        claim("c-2", "it-1", LUIS, "PENDING", 1);
        claim("c-3", "it-1", "third", "PENDING", 1);
        String code = code("c-1", student(ANA));

        MvcResult result = deliver(code, reception());

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("message").asText()).isEqualTo("Entrega confirmada");
        assertThat(body.get("claimId").asText()).isEqualTo("c-1");
        assertThat(body.get("claimantEmail").asText()).isEqualTo(ANA + "@konradlorenz.edu.co");
        assertThat(body.get("item").get("status").asText()).isEqualTo("DELIVERED");
        assertThat(body.get("item").get("pendingClaims").asInt()).isZero();
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("COMPLETED");
        assertThat(one("claims", "c-1").containsKey("slot")).isFalse();
        for (String other : List.of("c-2", "c-3")) {
            assertThat(one("claims", other).getString("status")).isEqualTo("CANCELLED");
            assertThat(one("claims", other).containsKey("slot")).as("the place is given back").isFalse();
        }
        assertThat(one("items", "it-1").getString("status")).isEqualTo("DELIVERED");
        assertThat(one("items", "it-1").getInteger("claimsSent")).isEqualTo(1);
        assertThat(count("itemEvents", new Document("type", "DELIVERED"))).isEqualTo(1);
        assertThat(count("itemEvents", new Document("type", "CLAIM_CANCELLED"))).isEqualTo(2);
        assertThat(count("itemEvents", new Document("type", "DELIVERED").append("actorId", ANA))).isZero();
        assertThat(output.getAll()).doesNotContain(code, "muñeco", "finder@konradlorenz");
    }

    @Test
    void wrongExpiredAndUsedCodesAreTheSame403() throws Exception {
        reserved(ANA);
        String used = code("c-1", student(ANA));
        assertThat(deliverStatus(used, reception())).isEqualTo(200);
        item("it-2", ItemStatus.RESERVED);
        claim("c-2", "it-2", LUIS, "CONFIRMED", 1);
        String expired = code("c-2", student(LUIS));
        mongoTemplate.getCollection("codes").updateMany(new Document("usedAt", null),
                new Document("$set", new Document("expiresAt", new Date(System.currentTimeMillis() - 1000))));

        List<String> bodies = new ArrayList<>();
        for (String c : List.of(WRONG, used, expired)) {
            MvcResult result = deliver(c, reception());
            assertThat(result.getResponse().getStatus()).as(c).isEqualTo(403);
            bodies.add(read(result.getResponse().getContentAsString()).get("message").asText());
        }
        assertThat(bodies).containsOnly(bodies.get(0));
        assertThat(one("claims", "c-2").getString("status")).isEqualTo("CONFIRMED");
    }

    @Test
    void theTenthWrongGuessLocksEvenARightCode() throws Exception {
        reserved(ANA);
        String right = code("c-1", student(ANA));
        for (int i = 0; i < 10; i++) {
            assertThat(deliverStatus(WRONG, reception())).isEqualTo(403);
        }

        MvcResult locked = deliver(right, reception());

        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(locked.getResponse().getHeader("Retry-After")).isNotNull();
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("CONFIRMED");
    }

    @Test
    void aMalformedCodeIs400AndNeitherSpendsNorCounts() throws Exception {
        reserved(ANA);
        String right = code("c-1", student(ANA));
        for (int i = 0; i < 12; i++) {
            assertThat(deliverStatus("bad" + i, reception())).isEqualTo(400);
        }
        assertThat(deliverStatus(right, reception())).isEqualTo(200);
    }

    @Test
    void receptionCannotDeliverAnObjectItClaimedAndTheCodeIsNotSpent() throws Exception {
        reserved(LUIS);
        String code = code("c-1", student(LUIS));
        RequestPostProcessor luisAtTheDesk = caller(LUIS, "ROLE_STAFF", "ROLE_RECEPTION");

        for (int i = 0; i < 12; i++) {
            assertThat(deliverStatus(code, luisAtTheDesk)).as("try " + i).isEqualTo(409);
        }

        assertThat(one("claims", "c-1").getString("status")).isEqualTo("CONFIRMED");
        assertThat(deliverStatus(code, reception())).as("somebody else at the desk, same code").isEqualTo(200);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_ADMIN", "ROLE_GUEST"})
    void onlyReceptionDelivers(String role) throws Exception {
        reserved(ANA);
        String code = code("c-1", student(ANA));
        assertThat(deliverStatus(code, caller(LUIS, role))).isEqualTo(403);
        assertThat(one("claims", "c-1").getString("status")).isEqualTo("CONFIRMED");
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_RECEPTION", "ROLE_ADMIN", "ROLE_GUEST"})
    void onlyTheCommunityAsksForACode(String role) throws Exception {
        reserved(ANA);
        assertThat(askCode("c-1", caller(ANA, role)).getResponse().getStatus()).isEqualTo(403);
    }

    @Test
    void twoDeliveriesWithTheSameCodeLeaveOne() throws Exception {
        for (int round = 0; round < 4; round++) {
            cleanData();
            reserved(ANA);
            String code = code("c-1", student(ANA));
            List<Integer> statuses = runTogether(List.of(() -> deliverStatus(code, reception()),
                    () -> deliverStatus(code, reception()), () -> deliverStatus(code, reception())));

            assertThat(statuses.stream().filter(s -> s == 200)).as("round " + round + " " + statuses).hasSize(1);
            assertThat(statuses.stream().filter(s -> s == 403)).hasSize(2);
            assertThat(count("itemEvents", new Document("type", "DELIVERED"))).isEqualTo(1);
        }
    }

    @Test
    void deliveringAndCancellingTogetherLeaveOneCoherentEnding() throws Exception {
        for (int round = 0; round < 6; round++) {
            cleanData();
            reserved(ANA);
            String code = code("c-1", student(ANA));
            List<Integer> statuses = runTogether(List.of(() -> deliverStatus(code, reception()),
                    () -> mockMvc.perform(post("/api/lost-and-found/me/claims/c-1/cancel").with(student(ANA)))
                            .andReturn().getResponse().getStatus()));

            String claim = one("claims", "c-1").getString("status");
            String item = one("items", "it-1").getString("status");
            if (claim.equals("COMPLETED")) {
                assertThat(item).as("round " + round + " " + statuses).isEqualTo("DELIVERED");
                assertThat(statuses).containsExactly(200, 409);
            } else {
                assertThat(claim).isEqualTo("CANCELLED");
                assertThat(item).as("round " + round + " " + statuses).isEqualTo("IN_STORAGE");
                assertThat(statuses.get(1)).isEqualTo(200);
                assertThat(statuses.get(0)).isIn(403, 409);
            }
            assertThat(count("itemEvents", new Document("type", "DELIVERED"))
                    + count("itemEvents", new Document("type", "CLAIM_CANCELLED"))).isEqualTo(1);
        }
    }

    @Test
    void noPendingClaimIsLeftOnADeliveredObjectWhileSomeoneClaimsAtTheSameTime() throws Exception {
        for (int round = 0; round < 6; round++) {
            cleanData();
            reserved(ANA);
            claim("c-2", "it-1", "third", "PENDING", 1);
            String code = code("c-1", student(ANA));
            runTogether(List.of(() -> deliverStatus(code, reception()),
                    () -> mockMvc.perform(post("/api/lost-and-found/items/it-1/claims")
                            .contentType(MediaType.APPLICATION_JSON).content("{\"description\":\"" + WORDS + "\"}")
                            .with(student(LUIS))).andReturn().getResponse().getStatus()));

            assertThat(one("items", "it-1").getString("status")).as("round " + round).isEqualTo("DELIVERED");
            assertThat(count("claims", new Document("itemId", "it-1").append("status", "PENDING")))
                    .as("pending claims on a delivered object").isZero();
        }
    }

    @Test
    void askingForACodeWhileReceptionReleasesNeverLeavesALiveCodeOfACancelledClaim() throws Exception {
        for (int round = 0; round < 6; round++) {
            cleanData();
            reserved(ANA);
            runTogether(List.of(() -> askCode("c-1", student(ANA)).getResponse().getStatus(),
                    () -> mockMvc.perform(post("/api/lost-and-found/reception/claims/c-1/release")
                            .contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"No vino en una semana.\"}")
                            .with(reception())).andReturn().getResponse().getStatus()));

            assertThat(one("claims", "c-1").getString("status")).isEqualTo("CANCELLED");
            assertThat(count("codes", new Document("subject", "c-1").append("usedAt", null)))
                    .as("live codes of a cancelled claim, round " + round).isZero();
        }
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
