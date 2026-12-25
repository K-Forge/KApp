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
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

@ExtendWith(OutputCaptureExtension.class)
class ClaimTest extends AbstractLostAndFoundTest {

    private static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";
    private static final String BODY = "{\"description\":\"" + WORDS + "\"}";
    private static final String FINDER = "finder-0000-4000-8000-000000000001";

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void item(String id, ItemStatus status) {
        Instant at = Instant.parse("2026-12-20T12:00:00Z");
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero del finder", "EC", "Edificio Central", "P2", "Piso 2",
                null, null, at, "2026-12-20", status, FINDER, "finder@konradlorenz.edu.co", at));
    }

    private MvcResult claim(String itemId, String body, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(post("/api/lost-and-found/items/" + itemId + "/claims")
                .contentType(MediaType.APPLICATION_JSON).content(body).with(who)).andReturn();
    }

    private int status(String itemId, RequestPostProcessor who) throws Exception {
        return claim(itemId, BODY, who).getResponse().getStatus();
    }

    private long count(String collection) {
        return mongoTemplate.getCollection(collection).countDocuments();
    }

    @Test
    void aClaimIsPendingAndTheAnswerHoldsOnlyPublicData(CapturedOutput output) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);

        MvcResult result = claim("it-1", BODY, student(ANA));

        assertThat(result.getResponse().getStatus()).isEqualTo(201);
        String text = result.getResponse().getContentAsString();
        JsonNode body = read(text);
        assertThat(body.get("status").asText()).isEqualTo("PENDING");
        assertThat(body.get("item").get("id").asText()).isEqualTo("it-1");
        assertThat(text).doesNotContain("description", "muñeco", "Llavero del finder", "finder", "@", "claimant");

        Document stored = mongoTemplate.getCollection("claims").find().first();
        assertThat(stored.getString("description")).isEqualTo(WORDS);
        assertThat(stored.getString("claimantId")).isEqualTo(ANA);
        assertThat(stored.getInteger("attempt")).isEqualTo(1);
        assertThat(stored.getInteger("slot")).isEqualTo(1);
        Document event = mongoTemplate.getCollection("itemEvents").find().first();
        assertThat(event.getString("type")).isEqualTo("CLAIM_SUBMITTED");
        assertThat(event.getString("claimId")).isEqualTo(body.get("id").asText());
        assertThat(event.getString("actorId")).isEqualTo(ANA);
        assertThat(output.getAll()).doesNotContain("muñeco", "llavero azul", ANA + "@", "konradlorenz.edu.co");
    }

    @Test
    void theFinderGetsTheSame409AsAnyoneElseRefused() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        item("it-2", ItemStatus.RESERVED);

        MvcResult finder = claim("it-1", BODY, student(FINDER));
        MvcResult late = claim("it-2", BODY, student(ANA));

        assertThat(finder.getResponse().getStatus()).isEqualTo(409);
        assertThat(late.getResponse().getStatus()).isEqualTo(409);
        JsonNode a = read(finder.getResponse().getContentAsString());
        JsonNode b = read(late.getResponse().getContentAsString());
        assertThat(a.get("message")).isEqualTo(b.get("message"));
        assertThat(finder.getResponse().getContentAsString()).doesNotContain(FINDER, "finder");
        assertThat(count("claims")).isZero();
    }

    @Test
    void anObjectThatDoesNotExistIs404() throws Exception {
        assertThat(status("nope", student(ANA))).isEqualTo(404);
    }

    @Test
    void aThirdClaimOnOneObjectIs409EvenAfterTheFirstTwoEnded() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        assertThat(status("it-1", student(ANA))).isEqualTo(201);
        assertThat(status("it-1", student(ANA))).isEqualTo(201);
        // End both: the limit counts what was sent, not what is open.
        mongoTemplate.getCollection("claims").updateMany(new Document(),
                new Document("$set", new Document("status", "REJECTED")).append("$unset", new Document("slot", "")));

        assertThat(status("it-1", student(ANA))).isEqualTo(409);
        assertThat(status("it-1", student(LUIS))).as("somebody else may").isEqualTo(201);
    }

    @Test
    void aFourthOpenClaimIs409AndAFinishedOneFreesItsPlace() throws Exception {
        for (int i = 1; i <= 4; i++) {
            item("it-" + i, ItemStatus.IN_STORAGE);
        }
        assertThat(status("it-1", student(ANA))).isEqualTo(201);
        assertThat(status("it-2", student(ANA))).isEqualTo(201);
        assertThat(status("it-3", student(ANA))).isEqualTo(201);
        assertThat(status("it-4", student(ANA))).isEqualTo(409);

        mongoTemplate.getCollection("claims").updateOne(new Document("itemId", "it-2"),
                new Document("$set", new Document("status", "CANCELLED")).append("$unset", new Document("slot", "")));
        assertThat(status("it-4", student(ANA))).isEqualTo(201);
        List<Integer> slots = new ArrayList<>();
        mongoTemplate.getCollection("claims").find(new Document("slot", new Document("$exists", true)))
                .forEach(d -> slots.add(d.getInteger("slot")));
        assertThat(slots).containsExactlyInAnyOrder(1, 2, 3);
    }

    @Test
    void sixSimultaneousClaimsByOnePersonOnSixObjectsLeaveExactlyThreeOpen() throws Exception {
        for (int round = 0; round < 4; round++) {
            cleanData();
            List<Callable<Integer>> calls = new ArrayList<>();
            for (int i = 0; i < 6; i++) {
                String id = "it-" + i;
                item(id, ItemStatus.IN_STORAGE);
                calls.add(() -> status(id, student(ANA)));
            }
            List<Integer> statuses = runTogether(calls);

            assertThat(statuses.stream().filter(s -> s == 201)).as("created in round " + round).hasSize(3);
            assertThat(statuses.stream().filter(s -> s == 409)).hasSize(3);
            assertThat(count("claims")).isEqualTo(3);
            assertThat(count("itemEvents")).as("one event per claim").isEqualTo(3);
        }
    }

    @Test
    void fourSimultaneousClaimsByOnePersonOnOneObjectLeaveExactlyTwo() throws Exception {
        for (int round = 0; round < 4; round++) {
            cleanData();
            item("it-1", ItemStatus.IN_STORAGE);
            List<Callable<Integer>> calls = new ArrayList<>();
            for (int i = 0; i < 4; i++) {
                calls.add(() -> status("it-1", student(ANA)));
            }
            List<Integer> statuses = runTogether(calls);

            assertThat(statuses.stream().filter(s -> s == 201)).as("created in round " + round).hasSize(2);
            assertThat(statuses.stream().filter(s -> s == 409)).hasSize(2);
            assertThat(count("claims")).isEqualTo(2);
        }
    }

    @Test
    void differentPeopleClaimingTheSameObjectTogetherAllSucceed() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 5; i++) {
            String who = "owner-" + i;
            calls.add(() -> status("it-1", student(who)));
        }
        assertThat(runTogether(calls)).containsOnly(201);
        assertThat(count("claims")).isEqualTo(5);
    }

    @Test
    void aBadDescriptionIs400AndWritesNothing() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        for (String body : List.of("{\"description\":\"corto\"}", "{\"description\":\"   \"}", "{}",
                "{\"description\":\"          a\"}", "{\"description\":\"  corto  \"}",
                "{\"description\":\"" + "x".repeat(501) + "\"}")) {
            assertThat(claim("it-1", body, student(ANA)).getResponse().getStatus()).as(body).isEqualTo(400);
        }
        assertThat(count("claims")).isZero();
        assertThat(count("itemEvents")).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_RECEPTION", "ROLE_ADMIN", "ROLE_UNASSIGNED", "ROLE_GUEST"})
    void onlyTheCommunityMayClaim(String role) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        assertThat(claim("it-1", BODY, caller(ANA, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(count("claims")).isZero();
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
