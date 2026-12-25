package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

/** "This also affects me": once per person, frozen when final, the author already counted, and the limit of 60 an hour. */
class AffectedTest extends AbstractReportTest {

    private static final String PATH = "/api/damage-reports/reports/";
    private static final Instant T0 = Instant.parse("2026-12-20T10:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void report(String id, ReportStatus status, String author, int affected) {
        mongoTemplate.insert(new StoredReport(id, "LIGHTING", "Las lámparas del pasillo llevan una semana apagadas.",
                "EC", "Edificio Central", "P2", "Piso 2", null, null, "2026-12-20", status, author,
                author + "@konradlorenz.edu.co", T0, T0, affected, status.isOpen() ? id + "|LIGHTING|EC|P2|-" : null));
    }

    private MvcResult join(String user, String id) throws Exception {
        return mockMvc.perform(put(PATH + id + "/affected").with(student(user))).andReturn();
    }

    private MvcResult leave(String user, String id) throws Exception {
        return mockMvc.perform(delete(PATH + id + "/affected").with(student(user))).andReturn();
    }

    private int count(String id) {
        return mongoTemplate.getCollection("reports").find(new Document("_id", id)).first().getInteger("affectedCount");
    }

    private long joined(String id) {
        return mongoTemplate.getCollection("reportAffected").countDocuments(new Document("reportId", id));
    }

    @Test
    void joiningTwiceCountsOnceAndLeavingTwiceTakesOneOff() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);

        for (int i = 0; i < 2; i++) {
            MvcResult added = join(LUIS, "r1");
            assertThat(added.getResponse().getStatus()).isEqualTo(200);
            JsonNode body = read(added.getResponse().getContentAsString());
            assertThat(body.get("reportId").asText()).isEqualTo("r1");
            assertThat(body.get("affectedCount").asInt()).isEqualTo(2);
            assertThat(body.get("affectedByMe").asBoolean()).isTrue();
        }
        assertThat(count("r1")).isEqualTo(2);

        for (int i = 0; i < 2; i++) {
            JsonNode body = read(leave(LUIS, "r1").getResponse().getContentAsString());
            assertThat(body.get("affectedCount").asInt()).isEqualTo(1);
            assertThat(body.get("affectedByMe").asBoolean()).isFalse();
        }
        assertThat(count("r1")).isEqualTo(1);
    }

    @Test
    void theListsAndTheReportShowWhetherTheCallerIsOnIt() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);
        report("r2", ReportStatus.VALIDATED, ANA, 1);
        join(LUIS, "r1");

        String list = mockMvc.perform(get("/api/damage-reports/reports").with(student(LUIS))).andReturn()
                .getResponse().getContentAsString();
        assertThat(read(list).get("items")).hasSize(2);
        for (JsonNode item : read(list).get("items")) {
            assertThat(item.get("affectedByMe").asBoolean()).as(item.get("id").asText())
                    .isEqualTo(item.get("id").asText().equals("r1"));
        }
        String one = mockMvc.perform(get(PATH + "r1").with(student(LUIS))).andReturn().getResponse().getContentAsString();
        assertThat(read(one).get("affectedByMe").asBoolean()).isTrue();
        assertThat(read(one).get("affectedCount").asInt()).isEqualTo(2);
        String other = mockMvc.perform(get(PATH + "r1").with(student("someone-else"))).andReturn().getResponse()
                .getContentAsString();
        assertThat(read(other).get("affectedByMe").asBoolean()).isFalse();
    }

    @Test
    void theAuthorIsAlreadyCountedAFinalReportIsFrozenAndWhatIsNotVisibleIsA404() throws Exception {
        report("mine", ReportStatus.REPORTED, ANA, 1);
        report("done", ReportStatus.RESOLVED, ANA, 3);
        report("gone", ReportStatus.DISMISSED, ANA, 1);
        report("back", ReportStatus.WITHDRAWN, ANA, 1);

        assertThat(join(ANA, "mine").getResponse().getStatus()).isEqualTo(409);
        assertThat(leave(ANA, "mine").getResponse().getStatus()).isEqualTo(409);
        assertThat(join(LUIS, "done").getResponse().getStatus()).isEqualTo(409);
        assertThat(leave(LUIS, "done").getResponse().getStatus()).isEqualTo(409);
        assertThat(count("done")).isEqualTo(3);
        for (String id : List.of("gone", "back", "nothing")) {
            assertThat(join(LUIS, id).getResponse().getStatus()).as(id).isEqualTo(404);
            assertThat(leave(LUIS, id).getResponse().getStatus()).as(id).isEqualTo(404);
        }
        assertThat(mongoTemplate.getCollection("reportAffected").countDocuments()).isZero();
    }

    @Test
    void anyoneButAStudentProfessorOrStaffIsRefusedWithoutWriting() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);
        RequestPostProcessor admin = caller("admin-1", "ROLE_ADMIN");

        assertThat(mockMvc.perform(put(PATH + "r1/affected").with(admin)).andReturn().getResponse().getStatus())
                .isEqualTo(403);
        assertThat(mockMvc.perform(put(PATH + "r1/affected")).andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(count("r1")).isEqualTo(1);
    }

    @org.junit.jupiter.api.RepeatedTest(30)
    void manyPeopleJoiningAtOnceAreAllCountedAndTheCountEqualsTheAuthorPlusTheDocuments() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 12; i++) {
            String user = "person-" + i;
            calls.add(() -> join(user, "r1").getResponse().getStatus());
        }

        List<Integer> statuses = atOnce(calls);

        assertThat(statuses).containsOnly(200);
        assertThat(count("r1")).isEqualTo(13);
        assertThat(joined("r1")).isEqualTo(12);
    }

    @Test
    void theSamePersonJoiningAtOnceCountsOnce() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);

        List<Integer> statuses = atOnce(List.of(() -> join(LUIS, "r1").getResponse().getStatus(),
                () -> join(LUIS, "r1").getResponse().getStatus(), () -> join(LUIS, "r1").getResponse().getStatus()));

        assertThat(statuses).containsOnly(200);
        assertThat(count("r1")).isEqualTo(2);
        assertThat(joined("r1")).isEqualTo(1);
    }

    @org.junit.jupiter.api.RepeatedTest(30)
    void joiningAndLeavingAtOnceNeverLeavesTheCountApartFromTheDocuments() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 8; i++) {
            String user = "person-" + i;
            calls.add(() -> join(user, "r1").getResponse().getStatus());
            calls.add(() -> leave(user, "r1").getResponse().getStatus());
        }

        List<Integer> statuses = atOnce(calls);

        assertThat(statuses).containsOnly(200);
        assertThat(count("r1")).isEqualTo((int) joined("r1") + 1);
    }

    @Test
    void joiningWhileTheReportClosesNeverCountsAfterItWasFrozen() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 12; i++) {
            String user = "person-" + i;
            calls.add(() -> join(user, "r1").getResponse().getStatus());
        }
        // A move of the report writes its own document, as the move of a maintenance person will.
        calls.add(() -> {
            mongoTemplate.getCollection("reports").updateOne(new Document("_id", "r1"),
                    new Document("$set", new Document("status", "RESOLVED")));
            return 0;
        });

        List<Integer> statuses = atOnce(calls);

        assertThat(statuses).allMatch(s -> s == 0 || s == 200 || s == 409);
        // Whatever the order was, what was counted is exactly what was stored, and nobody joins afterwards.
        assertThat(count("r1")).isEqualTo((int) joined("r1") + 1);
        int before = count("r1");
        assertThat(join("late-person", "r1").getResponse().getStatus()).isEqualTo(409);
        assertThat(count("r1")).isEqualTo(before);
    }

    @Test
    void theSixtyFirstChangeInAnHourIsA429AndARepeatThatChangesNothingDoesNotCount() throws Exception {
        for (int i = 0; i < 62; i++) {
            report("r" + i, ReportStatus.VALIDATED, ANA, 1);
        }
        for (int i = 0; i < 60; i++) {
            assertThat(join(LUIS, "r" + i).getResponse().getStatus()).as("change " + i).isEqualTo(200);
        }
        assertThat(join(LUIS, "r0").getResponse().getStatus()).as("a repeat is not a change").isEqualTo(200);
        assertThat(leave(LUIS, "r61").getResponse().getStatus()).as("neither is leaving what was never joined")
                .isEqualTo(200);

        MvcResult sixtyFirst = join(LUIS, "r60");

        assertThat(sixtyFirst.getResponse().getStatus()).isEqualTo(429);
        assertThat(Long.parseLong(sixtyFirst.getResponse().getHeader("Retry-After"))).isBetween(1L, 3600L);
        assertThat(count("r60")).as("the refused change left nothing raised").isEqualTo(1);
        assertThat(joined("r60")).isZero();
        assertThat(join("another-person", "r60").getResponse().getStatus()).as("the limit is per account")
                .isEqualTo(200);
    }

    @Test
    void theAnswersCarryNothingAboutWhoReported() throws Exception {
        report("r1", ReportStatus.VALIDATED, ANA, 1);

        String body = join(LUIS, "r1").getResponse().getContentAsString()
                + leave(LUIS, "r1").getResponse().getContentAsString();

        assertThat(body).doesNotContain("konradlorenz.edu.co").doesNotContain(ANA).doesNotContain("reportedBy");
    }

    /** Runs the calls on separate threads, released together, and returns what each answered. */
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
