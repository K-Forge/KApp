package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeService;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class HandInTest extends AbstractLostAndFoundTest {

    private static final String PATH = "/api/lost-and-found/items";
    private static final String DESCRIPTION = "Llavero azul con tres llaves y un muñeco de goma.";

    @Autowired
    CodeService codes;

    @BeforeEach
    void clean() {
        cleanData();
    }

    private String code() {
        return codes.issue(CodeKind.HAND_IN, null, DESK).code();
    }

    private static String form(String code, String category, String description, String place, Instant foundAt) {
        return "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"" + category + "\",\"description\":\""
                + description + "\",\"place\":" + place + ",\"foundAt\":\"" + foundAt + "\"}";
    }

    private static String valid(String code) {
        return form(code, "KEYS", DESCRIPTION, "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}",
                Instant.now().minus(1, ChronoUnit.HOURS));
    }

    private MvcResult send(String body, RequestPostProcessor who) throws Exception {
        return mockMvc.perform(post(PATH).contentType(MediaType.APPLICATION_JSON).content(body).with(who)).andReturn();
    }

    private long count(String collection) {
        return mongoTemplate.getCollection(collection).countDocuments();
    }

    @Test
    void aFormWithAGoodCodeStoresTheObjectAndItsEventAndSpendsTheCode() throws Exception {
        String code = code();
        MvcResult result = send(valid(code), student(ANA));

        assertThat(result.getResponse().getStatus()).isEqualTo(201);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("IN_STORAGE");
        assertThat(body.get("categoryName").asText()).isEqualTo("Llaves");
        assertThat(body.get("place").get("buildingCode").asText()).isEqualTo("EC");
        assertThat(body.get("foundOn").asText()).matches("\\d{4}-\\d{2}-\\d{2}");

        Document item = mongoTemplate.getCollection("items").find().first();
        assertThat(item.getString("description")).isEqualTo(DESCRIPTION);
        assertThat(item.getString("handedInBy")).isEqualTo(ANA);
        List<Document> events = mongoTemplate.getCollection("itemEvents").find().into(new ArrayList<>());
        assertThat(events).hasSize(1);
        assertThat(events.get(0).getString("type")).isEqualTo("HANDED_IN");
        assertThat(events.get(0).getString("itemId")).isEqualTo(body.get("id").asText());
        assertThat(events.get(0).getString("actorId")).isEqualTo(ANA);

        // The code is spent: the same one again is the same 403 as a wrong one.
        MvcResult again = send(valid(code), student(LUIS));
        assertThat(again.getResponse().getStatus()).isEqualTo(403);
        assertThat(count("items")).isEqualTo(1);
    }

    @Test
    void aClockAFewMinutesAheadIsAcceptedAndKeptAsTheServersTime() throws Exception {
        Instant before = Instant.now();
        String body = form(code(), "KEYS", DESCRIPTION, "{\"buildingCode\":\"EC\"}", before.plus(3, ChronoUnit.MINUTES));
        assertThat(send(body, student(ANA)).getResponse().getStatus()).isEqualTo(201);

        Document item = mongoTemplate.getCollection("items").find().first();
        Instant stored = item.getDate("foundAt").toInstant();
        assertThat(stored).isBetween(before.minusSeconds(1), Instant.now().plusSeconds(1));
    }

    @Test
    void theAnswerNeverCarriesTheDescriptionNorAnyE_mail() throws Exception {
        String body = send(valid(code()), student(ANA)).getResponse().getContentAsString();
        assertThat(body).doesNotContain("description", "Llavero", "email", "@", "handedInBy");
    }

    @Test
    void aWrongCodeIs403AndStoresNothing() throws Exception {
        assertThat(send(valid("ZZZZZZZZ"), student(ANA)).getResponse().getStatus()).isEqualTo(403);
        assertThat(count("items")).isZero();
        assertThat(count("itemEvents")).isZero();
    }

    @Test
    void aFormThatIsWrongIs400AndLeavesTheCodeValidAndUncounted() throws Exception {
        String code = code();
        Instant fine = Instant.now().minus(1, ChronoUnit.HOURS);
        String place = "{\"buildingCode\":\"EC\"}";
        List<String> bad = List.of(
                form(code, "NOT_A_CATEGORY", DESCRIPTION, place, fine),
                form(code, "KEYS", "cuat", place, fine),
                form(code, "KEYS", DESCRIPTION, place, Instant.now().plus(10, ChronoUnit.MINUTES)),
                form(code, "KEYS", DESCRIPTION, place, Instant.now().minus(31, ChronoUnit.DAYS)),
                form(code, "KEYS", DESCRIPTION, "{\"buildingCode\":\"EC\",\"spaceCode\":\"P2-101\"}", fine),
                form(code, "KEYS", DESCRIPTION, "{\"buildingCode\":\"\"}", fine),
                form("not-a-code", "KEYS", DESCRIPTION, place, fine));
        for (int round = 0; round < 3; round++) { // more 400s than the limit of wrong codes
            for (String body : bad) {
                assertThat(send(body, student(ANA)).getResponse().getStatus()).as(body).isEqualTo(400);
            }
        }

        assertThat(count("codeAttempts")).as("a 400 is not an attempt").isZero();
        assertThat(count("items")).isZero();
        assertThat(send(valid(code), student(ANA)).getResponse().getStatus()).as("the code is still valid").isEqualTo(201);
    }

    @Test
    void sixWrongCodesLockTheAccountEvenForARightOne() throws Exception {
        String right = code();
        for (int i = 0; i < 5; i++) {
            assertThat(send(valid("ZZZZZZZZ"), student(ANA)).getResponse().getStatus()).isEqualTo(403);
        }
        MvcResult locked = send(valid(right), student(ANA));
        assertThat(locked.getResponse().getStatus()).isEqualTo(429);
        assertThat(locked.getResponse().getHeader("Retry-After")).isNotBlank();
        assertThat(send(valid(right), student(LUIS)).getResponse().getStatus()).as("somebody else").isEqualTo(201);
    }

    @Test
    void eightSimultaneousFormsWithOneCodeStoreOneObjectAndOneEvent() throws Exception {
        for (int round = 0; round < 5; round++) {
            cleanData();
            String code = code();
            List<Callable<Integer>> calls = new ArrayList<>();
            for (int i = 0; i < 8; i++) {
                String user = "finder-" + round + "-" + i;
                calls.add(() -> send(valid(code), student(user)).getResponse().getStatus());
            }
            List<Integer> statuses = runTogether(calls);

            assertThat(statuses.stream().filter(s -> s == 201)).as("created in round " + round).hasSize(1);
            assertThat(statuses.stream().filter(s -> s == 403)).hasSize(7);
            assertThat(count("items")).isEqualTo(1);
            assertThat(count("itemEvents")).isEqualTo(1);
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF"})
    void theThreeProfilesMayHandInAndAPersonInReceptionWithAProfileToo(String role) throws Exception {
        assertThat(send(valid(code()), caller(ANA, role)).getResponse().getStatus()).isEqualTo(201);
        assertThat(send(valid(code()), reception()).getResponse().getStatus()).isEqualTo(201);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_RECEPTION", "ROLE_ADMIN", "ROLE_UNASSIGNED", "ROLE_GUEST"})
    void anyoneElseIsRefusedBeforeTheCodeIsLooked(String role) throws Exception {
        String code = code();
        assertThat(send(valid(code), caller(ANA, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(count("codeAttempts")).isZero();
        assertThat(send(valid(code), student(ANA)).getResponse().getStatus()).as("the code was not spent").isEqualTo(201);
    }

    @Test
    void noTokenIsUnauthorized() throws Exception {
        mockMvc.perform(post(PATH).contentType(MediaType.APPLICATION_JSON).content(valid("K7QM2XRP")))
                .andExpect(status().isUnauthorized());
    }

    private <T> List<T> runTogether(List<Callable<T>> calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.size());
        try {
            CountDownLatch ready = new CountDownLatch(calls.size());
            CountDownLatch go = new CountDownLatch(1);
            List<Future<T>> futures = new ArrayList<>();
            for (Callable<T> call : calls) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    return call.call();
                }));
            }
            ready.await();
            go.countDown();
            List<T> out = new ArrayList<>();
            for (Future<T> f : futures) {
                out.add(f.get());
            }
            return out;
        } finally {
            pool.shutdownNow();
        }
    }
}
