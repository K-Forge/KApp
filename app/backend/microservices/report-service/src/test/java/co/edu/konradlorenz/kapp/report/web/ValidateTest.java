package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.RepeatedTest;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** Validating and starting: moves that do not close, and the one points event a validation leaves for its author. */
class ValidateTest extends AbstractReportTest {

    private static final String BASE = "/api/damage-reports/";
    private static final String TEXT = "Las lámparas del pasillo del piso 2 llevan una semana apagadas.";
    private static final String REASON = "El texto nombra a una persona. Vuelve a enviarlo sin el nombre.";

    @BeforeEach
    void clean() {
        cleanData();
    }

    private String sent(String user, String category) throws Exception {
        String body = "{\"categoryCode\":\"" + category + "\",\"description\":\"" + TEXT
                + "\",\"place\":{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}}";
        MvcResult created = mockMvc.perform(post(BASE + "reports").contentType(MediaType.APPLICATION_JSON)
                .content(body).with(student(user))).andReturn();
        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        return read(created.getResponse().getContentAsString()).get("id").asText();
    }

    private MvcResult maint(String id, String action) throws Exception {
        return mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/" + action).with(maintenance())).andReturn();
    }

    private Document stored(String id) {
        return mongoTemplate.getCollection("reports").find(new Document("_id", id)).first();
    }

    private int open(String user) {
        Document quota = mongoTemplate.getCollection("reportQuota").find(new Document("_id", user)).first();
        return quota == null ? 0 : quota.getInteger("open");
    }

    private List<Document> outbox() {
        return mongoTemplate.getCollection("reportOutbox").find().into(new ArrayList<>());
    }

    @Test
    void validatingMakesTheTextPublicLeavesOnePointsEventAndFreesNothing() throws Exception {
        String id = sent(ANA, "LIGHTING");
        String before = mockMvc.perform(get(BASE + "reports/" + id).with(student(LUIS))).andReturn().getResponse()
                .getContentAsString();
        assertThat(read(before).get("description").isNull()).isTrue();

        MvcResult done = maint(id, "validate");

        assertThat(done.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(done.getResponse().getContentAsString()).get("status").asText()).isEqualTo("VALIDATED");
        String after = mockMvc.perform(get(BASE + "reports/" + id).with(student(LUIS))).andReturn().getResponse()
                .getContentAsString();
        assertThat(read(after).get("description").asText()).isEqualTo(TEXT);
        // Validating is not closing: the key and the author's place are still taken.
        assertThat(stored(id).getString("openKey")).isNotNull();
        assertThat(open(ANA)).isEqualTo(1);
        assertThat(sentTheSameAgain(ANA)).as("the same damage is still one open report").isEqualTo(409);
        // The one event of points, and nothing a person typed in it.
        List<Document> messages = outbox();
        assertThat(messages).hasSize(1);
        Document message = messages.get(0);
        assertThat(message.keySet()).filteredOn(k -> !k.equals("_class"))
                .containsExactlyInAnyOrder("_id", "kind", "userId", "reportId", "points", "at");
        assertThat(message.getString("kind")).isEqualTo("REPORT_VALIDATED");
        assertThat(message.getString("userId")).isEqualTo(ANA);
        assertThat(message.getString("reportId")).isEqualTo(id);
        assertThat(message.getInteger("points")).isEqualTo(10);
        assertThat(message.toJson()).doesNotContain(TEXT).doesNotContain("konradlorenz.edu.co");
        assertThat(maint(id, "validate").getResponse().getStatus()).as("twice").isEqualTo(409);
        assertThat(outbox()).hasSize(1);
    }

    private int sentTheSameAgain(String user) throws Exception {
        String body = "{\"categoryCode\":\"LIGHTING\",\"description\":\"" + TEXT
                + "\",\"place\":{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}}";
        return mockMvc.perform(post(BASE + "reports").contentType(MediaType.APPLICATION_JSON).content(body)
                .with(student(user))).andReturn().getResponse().getStatus();
    }

    @Test
    void startingKeepsTheReportOpenAndOnlyResolvingFreesTheKeyAndThePlace() throws Exception {
        String id = sent(ANA, "LIGHTING");

        assertThat(maint(id, "start").getResponse().getStatus()).as("not validated yet").isEqualTo(409);
        maint(id, "validate");
        MvcResult started = maint(id, "start");

        assertThat(started.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(started.getResponse().getContentAsString()).get("status").asText()).isEqualTo("IN_PROGRESS");
        assertThat(stored(id).getString("openKey")).isNotNull();
        assertThat(open(ANA)).isEqualTo(1);
        assertThat(maint(id, "start").getResponse().getStatus()).as("twice").isEqualTo(409);
        assertThat(maint(id, "validate").getResponse().getStatus()).as("after starting").isEqualTo(409);
        assertThat(outbox()).hasSize(1);
        assertThat(mongoTemplate.getCollection("reportEvents").find(new Document("reportId", id)).into(new ArrayList<>())
                .stream().map(d -> d.getString("type"))).containsExactlyInAnyOrder("REPORTED", "VALIDATED", "STARTED");

        assertThat(maint(id, "resolve").getResponse().getStatus()).isEqualTo(200);
        assertThat(stored(id).containsKey("openKey")).isFalse();
        assertThat(open(ANA)).isZero();
    }

    @Test
    void nobodyValidatesTheirOwnReportAndNothingIsWrittenWhenTheyTry() throws Exception {
        String id = sent(ANA, "LIGHTING");
        RequestPostProcessor anaAsMaintenance = caller(ANA, "ROLE_STAFF", "ROLE_MAINTENANCE");

        MvcResult own = mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/validate").with(anaAsMaintenance))
                .andReturn();

        assertThat(own.getResponse().getStatus()).isEqualTo(409);
        assertThat(stored(id).getString("status")).isEqualTo("REPORTED");
        assertThat(outbox()).isEmpty();
        assertThat(mongoTemplate.getCollection("reportEvents").countDocuments(new Document("reportId", id))).isEqualTo(1);
        // The same person may start and resolve work on their own report: only validating and dismissing need a second.
        assertThat(maint(id, "validate").getResponse().getStatus()).isEqualTo(200);
        assertThat(mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/start").with(anaAsMaintenance))
                .andReturn().getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void twoValidationsAtOnceMakeOneMoveAndOneEvent() throws Exception {
        String id = sent(ANA, "LIGHTING");

        List<Integer> statuses = atOnce(List.of(() -> maint(id, "validate").getResponse().getStatus(),
                () -> maint(id, "validate").getResponse().getStatus()));

        Collections.sort(statuses);
        assertThat(statuses).containsExactly(200, 409);
        assertThat(outbox()).hasSize(1);
    }

    private List<String> historyOf(String id) {
        List<String> types = new ArrayList<>();
        mongoTemplate.getCollection("reportEvents").find(new Document("reportId", id))
                .forEach(d -> types.add(d.getString("type")));
        return types;
    }

    private long pointsOf(String id) {
        return outbox().stream().filter(d -> id.equals(d.getString("reportId"))).count();
    }

    /**
     * Validating and dismissing at once have two legal stories, and both end DISMISSED: validate won and the dismissal
     * came after it ({@code VALIDATED} to {@code DISMISSED} is allowed), or dismiss won and validate found a closed
     * report. The points event exists if and only if the history has {@code VALIDATED}, never deduced from the state.
     */
    @RepeatedTest(10)
    void validatingAgainstDismissingHasTwoLegalStoriesAndPointsFollowTheHistory() throws Exception {
        cleanData();
        String id = sent(ANA, "LIGHTING");

        List<Integer> answers = atOnce(List.of(() -> maint(id, "validate").getResponse().getStatus(),
                () -> mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/dismiss")
                        .contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"" + REASON + "\"}")
                        .with(maintenance())).andReturn().getResponse().getStatus()));

        List<String> history = historyOf(id);
        assertThat(stored(id).getString("status")).isEqualTo("DISMISSED");
        assertThat(answers.get(1)).as("the dismissal always succeeds").isEqualTo(200);
        if (history.contains("VALIDATED")) {
            assertThat(answers).as("validate won, the dismissal came after").containsExactly(200, 200);
            assertThat(history).containsExactlyInAnyOrder("REPORTED", "VALIDATED", "DISMISSED");
        } else {
            assertThat(answers).as("dismiss won, validate found a closed report").containsExactly(409, 200);
            assertThat(history).containsExactlyInAnyOrder("REPORTED", "DISMISSED");
        }
        assertThat(pointsOf(id)).as("a point event if and only if there was a validation")
                .isEqualTo(history.contains("VALIDATED") ? 1 : 0);
        assertThat(open(ANA)).as("the dismissal freed the place once").isZero();
    }

    @RepeatedTest(10)
    void validatingAgainstWithdrawingIsOneOrTheOtherAndPointsFollowTheHistory() throws Exception {
        cleanData();
        String id = sent(ANA, "LIGHTING");

        List<Integer> answers = atOnce(List.of(() -> maint(id, "validate").getResponse().getStatus(),
                () -> mockMvc.perform(post(BASE + "reports/" + id + "/withdraw").with(student(ANA))).andReturn()
                        .getResponse().getStatus()));

        List<String> history = historyOf(id);
        if (stored(id).getString("status").equals("VALIDATED")) {
            assertThat(answers).containsExactly(200, 409);
            assertThat(history).containsExactlyInAnyOrder("REPORTED", "VALIDATED");
            assertThat(pointsOf(id)).isEqualTo(1);
            assertThat(open(ANA)).isEqualTo(1);
        } else {
            assertThat(stored(id).getString("status")).isEqualTo("WITHDRAWN");
            assertThat(answers).containsExactly(409, 200);
            assertThat(history).containsExactlyInAnyOrder("REPORTED", "WITHDRAWN");
            assertThat(pointsOf(id)).isZero();
            assertThat(open(ANA)).isZero();
        }
    }

    @Test
    void onlyMaintenanceValidatesOrStartsAndNobodyElseNotEvenAnAdministrator() throws Exception {
        String id = sent(ANA, "LIGHTING");

        for (RequestPostProcessor who : List.of(student(LUIS), caller("p-1", "ROLE_PROFESSOR"),
                caller("a-1", "ROLE_ADMIN"), caller("g-1", "ROLE_GUEST"))) {
            for (String action : List.of("validate", "start")) {
                assertThat(mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/" + action).with(who)).andReturn()
                        .getResponse().getStatus()).as(action).isEqualTo(403);
            }
        }
        assertThat(maint("nothing", "validate").getResponse().getStatus()).isEqualTo(404);
        assertThat(stored(id).getString("status")).isEqualTo("REPORTED");
        assertThat(outbox()).isEmpty();
    }

    @Test
    void theAnswerIsMaintenanceOnlyAndAMemberRouteNeverShowsWhoSent() throws Exception {
        String id = sent(ANA, "LIGHTING");
        JsonNode body = read(maint(id, "validate").getResponse().getContentAsString());
        assertThat(body.get("reportedByEmail").asText()).endsWith("@konradlorenz.edu.co");

        String member = mockMvc.perform(get(BASE + "reports/" + id).with(student(LUIS))).andReturn().getResponse()
                .getContentAsString();
        assertThat(member).doesNotContain("konradlorenz.edu.co").doesNotContain("reportedBy").doesNotContain(ANA);
    }

    private List<Integer> atOnce(List<Callable<Integer>> calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.size());
        CountDownLatch ready = new CountDownLatch(calls.size());
        CountDownLatch go = new CountDownLatch(1);
        try {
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
            List<Integer> results = new ArrayList<>();
            for (Future<Integer> future : futures) {
                results.add(future.get());
            }
            return results;
        } finally {
            pool.shutdownNow();
        }
    }
}
