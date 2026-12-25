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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

/** The moves that close a report: resolve, dismiss and withdraw, and what each must do in the same transaction. */
class MovesTest extends AbstractReportTest {

    private static final String BASE = "/api/damage-reports/";
    private static final String TEXT = "Las lámparas del pasillo del piso 2 llevan una semana apagadas.";
    private static final String REASON = "El texto nombra a una persona. Vuelve a enviarlo sin el nombre.";

    @BeforeEach
    void clean() {
        cleanData();
    }

    /** A real report through the real route, so its open key and its place in the quota are the real ones. */
    private String sent(String user, String category) throws Exception {
        String body = "{\"categoryCode\":\"" + category + "\",\"description\":\"" + TEXT
                + "\",\"place\":{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}}";
        MvcResult created = mockMvc.perform(post(BASE + "reports").contentType(MediaType.APPLICATION_JSON)
                .content(body).with(student(user))).andReturn();
        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        return read(created.getResponse().getContentAsString()).get("id").asText();
    }

    private void setStatus(String id, String status) {
        mongoTemplate.getCollection("reports").updateOne(new Document("_id", id),
                new Document("$set", new Document("status", status)));
    }

    private MvcResult resolve(String id) throws Exception {
        return mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/resolve").with(maintenance())).andReturn();
    }

    private MvcResult dismiss(String id, RequestPostProcessor who, String reason) throws Exception {
        return mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/dismiss")
                .contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"" + reason + "\"}").with(who)).andReturn();
    }

    private MvcResult withdraw(String user, String id) throws Exception {
        return mockMvc.perform(post(BASE + "reports/" + id + "/withdraw").with(student(user))).andReturn();
    }

    private MvcResult join(String user, String id) throws Exception {
        return mockMvc.perform(put(BASE + "reports/" + id + "/affected").with(student(user))).andReturn();
    }

    private Document stored(String id) {
        return mongoTemplate.getCollection("reports").find(new Document("_id", id)).first();
    }

    private int open(String user) {
        Document quota = mongoTemplate.getCollection("reportQuota").find(new Document("_id", user)).first();
        return quota == null ? 0 : quota.getInteger("open");
    }

    private List<Document> events(String id) {
        return mongoTemplate.getCollection("reportEvents").find(new Document("reportId", id)).into(new ArrayList<>());
    }

    @Test
    void resolvingClosesTheReportFreesTheOpenKeyAndThePlaceOnceAndWritesTheHistory() throws Exception {
        String id = sent(ANA, "LIGHTING");
        setStatus(id, "IN_PROGRESS");
        assertThat(open(ANA)).isEqualTo(1);
        assertThat(stored(id).getString("openKey")).isNotNull();

        MvcResult resolved = resolve(id);

        assertThat(resolved.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(resolved.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("RESOLVED");
        assertThat(body.get("reportedByEmail").asText()).isEqualTo(ANA + "@konradlorenz.edu.co");
        assertThat(body.get("description").asText()).isEqualTo(TEXT);
        assertThat(stored(id).containsKey("openKey")).isFalse();
        assertThat(open(ANA)).isZero();
        List<Document> history = events(id);
        assertThat(history).hasSize(2);
        assertThat(history.stream().map(d -> d.getString("type"))).containsExactlyInAnyOrder("REPORTED", "RESOLVED");
        assertThat(sent(ANA, "LIGHTING")).as("the same damage can be reported again").isNotEqualTo(id);
        assertThat(resolve(id).getResponse().getStatus()).as("resolving twice").isEqualTo(409);
        assertThat(open(ANA)).isEqualTo(1);
    }

    @Test
    void aReportThatCannotBeResolvedIsA409AndChangesNothing() throws Exception {
        String id = sent(ANA, "LIGHTING");

        assertThat(resolve(id).getResponse().getStatus()).as("still REPORTED").isEqualTo(409);
        assertThat(stored(id).getString("status")).isEqualTo("REPORTED");
        assertThat(open(ANA)).isEqualTo(1);
        assertThat(events(id)).hasSize(1);
        assertThat(mockMvc.perform(post(BASE + "maintenance/reports/nothing/resolve").with(maintenance()))
                .andReturn().getResponse().getStatus()).isEqualTo(404);
    }

    @Test
    void twoResolvesAtOnceMakeOneMoveAndFreeOnePlace() throws Exception {
        String id = sent(ANA, "LIGHTING");
        sent(ANA, "PLUMBING");
        setStatus(id, "VALIDATED");

        List<Integer> statuses = atOnce(List.of(() -> resolve(id).getResponse().getStatus(),
                () -> resolve(id).getResponse().getStatus()));

        Collections.sort(statuses);
        assertThat(statuses).containsExactly(200, 409);
        assertThat(open(ANA)).as("two were open, one closed, once").isEqualTo(1);
        assertThat(events(id)).hasSize(2);
    }

    @Test
    void aResolveAndADismissalAtOnceMakeOneMoveAndFreeOnePlace() throws Exception {
        String id = sent(ANA, "LIGHTING");
        sent(ANA, "PLUMBING");
        setStatus(id, "VALIDATED");

        List<Integer> statuses = atOnce(List.of(() -> resolve(id).getResponse().getStatus(),
                () -> dismiss(id, maintenance(), REASON).getResponse().getStatus()));

        Collections.sort(statuses);
        assertThat(statuses).containsExactly(200, 409);
        assertThat(open(ANA)).isEqualTo(1);
        assertThat(events(id)).hasSize(2);
        assertThat(stored(id).getString("status")).isIn("RESOLVED", "DISMISSED");
    }

    @RepeatedTest(10)
    void joiningWhileTheReportIsResolvedNeverCountsOnAClosedReport() throws Exception {
        cleanData();
        String id = sent(ANA, "LIGHTING");
        setStatus(id, "VALIDATED");
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 6; i++) {
            String user = "person-" + i;
            calls.add(() -> join(user, id).getResponse().getStatus());
        }
        calls.add(() -> resolve(id).getResponse().getStatus());

        List<Integer> statuses = atOnce(calls);

        assertThat(statuses).allMatch(s -> s == 200 || s == 409);
        Document report = stored(id);
        long joined = mongoTemplate.getCollection("reportAffected").countDocuments(new Document("reportId", id));
        assertThat(report.getString("status")).isEqualTo("RESOLVED");
        assertThat(report.getInteger("affectedCount")).as("frozen at what was stored").isEqualTo((int) joined + 1);
        assertThat(join("late", id).getResponse().getStatus()).isEqualTo(409);
        assertThat(stored(id).getInteger("affectedCount")).isEqualTo((int) joined + 1);
        assertThat(open(ANA)).isZero();
    }

    @RepeatedTest(10)
    void withdrawingWhileSomeoneJoinsEitherWithdrawsAloneOrKeepsTheReportButNeverBoth() throws Exception {
        cleanData();
        String id = sent(ANA, "LIGHTING");
        List<Callable<Integer>> calls = List.of(() -> withdraw(ANA, id).getResponse().getStatus(),
                () -> join(LUIS, id).getResponse().getStatus());

        List<Integer> statuses = atOnce(calls);

        Document report = stored(id);
        long joined = mongoTemplate.getCollection("reportAffected").countDocuments(new Document("reportId", id));
        if (report.getString("status").equals("WITHDRAWN")) {
            // A withdrawn report is invisible to everybody but its author, so for the person joining it no longer
            // exists: 404, the same as reading it. (A resolved one is still visible and frozen, which is a 409.)
            assertThat(statuses).containsExactly(200, 404);
            assertThat(joined).isZero();
            assertThat(report.getInteger("affectedCount")).isEqualTo(1);
            assertThat(open(ANA)).isZero();
        } else {
            assertThat(report.getString("status")).isEqualTo("REPORTED");
            assertThat(statuses).containsExactly(409, 200);
            assertThat(joined).isEqualTo(1);
            assertThat(report.getInteger("affectedCount")).isEqualTo(2);
            assertThat(open(ANA)).isEqualTo(1);
        }
    }

    @Test
    void withdrawingIsTheAuthorsAloneWhileReportedAndAloneAndLeavesNothingDeleted() throws Exception {
        String id = sent(ANA, "LIGHTING");

        assertThat(withdraw(LUIS, id).getResponse().getStatus()).as("not the author's: no such report").isEqualTo(404);
        MvcResult done = withdraw(ANA, id);

        assertThat(done.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(done.getResponse().getContentAsString());
        assertThat(body.get("status").asText()).isEqualTo("WITHDRAWN");
        assertThat(body.get("mine").asBoolean()).isTrue();
        assertThat(stored(id).getString("description")).as("nothing is deleted").isEqualTo(TEXT);
        assertThat(events(id).stream().map(d -> d.getString("type"))).containsExactlyInAnyOrder("REPORTED", "WITHDRAWN");
        assertThat(open(ANA)).isZero();
        assertThat(withdraw(ANA, id).getResponse().getStatus()).as("twice").isEqualTo(409);
        // Gone from the public list and from everybody else's reading, still the author's.
        assertThat(mockMvc.perform(get(BASE + "reports").with(student(LUIS))).andReturn().getResponse()
                .getContentAsString()).doesNotContain(id);
        assertThat(mockMvc.perform(get(BASE + "reports/" + id).with(student(LUIS))).andReturn().getResponse()
                .getStatus()).isEqualTo(404);
        assertThat(mockMvc.perform(get(BASE + "me/reports").with(student(ANA))).andReturn().getResponse()
                .getContentAsString()).contains(id);
    }

    @Test
    void aReportOthersJoinedOrMaintenanceValidatedCannotBeWithdrawn() throws Exception {
        String joined = sent(ANA, "LIGHTING");
        String validated = sent(ANA, "PLUMBING");
        join(LUIS, joined);
        setStatus(validated, "VALIDATED");

        assertThat(withdraw(ANA, joined).getResponse().getStatus()).isEqualTo(409);
        assertThat(withdraw(ANA, validated).getResponse().getStatus()).isEqualTo(409);
        assertThat(stored(joined).getString("status")).isEqualTo("REPORTED");
        assertThat(open(ANA)).isEqualTo(2);
        // The one who joined leaves, and then the author may withdraw.
        mockMvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                .delete(BASE + "reports/" + joined + "/affected").with(student(LUIS)));
        assertThat(withdraw(ANA, joined).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void dismissingNeedsAReasonAndASecondPersonAndTheAuthorAloneReadsTheReason() throws Exception {
        String id = sent(ANA, "LIGHTING");
        RequestPostProcessor anaAsMaintenance = caller(ANA, "ROLE_STAFF", "ROLE_MAINTENANCE");

        assertThat(dismiss(id, maintenance(), "corto").getResponse().getStatus()).as("a short reason").isEqualTo(400);
        assertThat(dismiss(id, maintenance(), "x".repeat(301)).getResponse().getStatus()).as("a long one").isEqualTo(400);
        assertThat(dismiss(id, anaAsMaintenance, REASON).getResponse().getStatus()).as("their own").isEqualTo(409);
        assertThat(stored(id).getString("status")).isEqualTo("REPORTED");
        assertThat(open(ANA)).isEqualTo(1);

        MvcResult done = dismiss(id, maintenance(), REASON);

        assertThat(done.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(done.getResponse().getContentAsString()).get("dismissalReason").asText()).isEqualTo(REASON);
        assertThat(open(ANA)).isZero();
        assertThat(stored(id).containsKey("openKey")).isFalse();
        JsonNode mine = read(mockMvc.perform(get(BASE + "me/reports").with(student(ANA))).andReturn().getResponse()
                .getContentAsString()).get("items").get(0);
        assertThat(mine.get("status").asText()).isEqualTo("DISMISSED");
        assertThat(mine.get("dismissalReason").asText()).isEqualTo(REASON);
        assertThat(read(mockMvc.perform(get(BASE + "reports/" + id).with(student(ANA))).andReturn().getResponse()
                .getContentAsString()).get("dismissalReason").asText()).isEqualTo(REASON);
        for (String url : List.of("reports/" + id, "reports", "reports?status=VALIDATED")) {
            String others = mockMvc.perform(get(BASE + url).with(student(LUIS))).andReturn().getResponse().getContentAsString();
            assertThat(others).as(url).doesNotContain(REASON);
        }
        assertThat(dismiss(id, maintenance(), REASON).getResponse().getStatus()).as("a second dismissal").isEqualTo(409);
    }

    @Test
    void onlyMaintenanceMovesAReportAndNobodyElseNotEvenAnAdministrator() throws Exception {
        String id = sent(ANA, "LIGHTING");
        setStatus(id, "VALIDATED");

        for (RequestPostProcessor who : List.of(student(LUIS), caller("p-1", "ROLE_PROFESSOR"), caller("a-1", "ROLE_ADMIN"),
                caller("g-1", "ROLE_GUEST"))) {
            assertThat(mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/resolve").with(who)).andReturn()
                    .getResponse().getStatus()).isEqualTo(403);
            assertThat(dismiss(id, who, REASON).getResponse().getStatus()).isEqualTo(403);
        }
        assertThat(mockMvc.perform(post(BASE + "maintenance/reports/" + id + "/resolve")).andReturn().getResponse()
                .getStatus()).isEqualTo(401);
        assertThat(stored(id).getString("status")).isEqualTo("VALIDATED");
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
