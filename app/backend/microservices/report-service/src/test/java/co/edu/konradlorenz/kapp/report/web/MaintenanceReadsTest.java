package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

/** What maintenance reads: every report with its text and author, one report, and the history in a stable order. */
class MaintenanceReadsTest extends AbstractReportTest {

    private static final String M = "/api/damage-reports/maintenance/reports";
    private static final String TEXT = "Texto que solo su autor y mantenimiento leen antes de validar.";
    private static final String REASON = "El texto nombra a una persona. Vuelve a enviarlo sin el nombre.";
    private static final Instant T0 = Instant.parse("2026-12-20T10:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void put(String id, ReportStatus status, String author, String category, String floor, int minute) {
        mongoTemplate.insert(new StoredReport(id, category, TEXT, "EC", "Edificio Central", floor,
                floor == null ? null : "Piso " + floor.substring(1), null, null, "2026-12-20", status, author,
                author + "@konradlorenz.edu.co", T0.plusSeconds(60L * minute), T0.plusSeconds(60L * minute), 1,
                status.isOpen() ? id + "|k" : null));
    }

    private MvcResult call(String url) throws Exception {
        return mockMvc.perform(get(url).with(maintenance())).andReturn();
    }

    private List<String> ids(MvcResult result) throws Exception {
        List<String> ids = new ArrayList<>();
        read(result.getResponse().getContentAsString()).get("items").forEach(i -> ids.add(i.get("id").asText()));
        return ids;
    }

    @Test
    void everyReportInEveryStateComesWithItsTextItsAuthorAndTheReasonOfADismissal() throws Exception {
        for (ReportStatus status : ReportStatus.values()) {
            put("r-" + status, status, ANA, "LIGHTING", "P2", status.ordinal());
        }
        mongoTemplate.insert(new StoredReportEvent("e1", "r-DISMISSED", EventType.DISMISSED, T0, MAINT,
                ReportStatus.REPORTED, ReportStatus.DISMISSED, REASON));

        MvcResult all = call(M + "?limit=50");

        assertThat(ids(all)).containsExactly("r-WITHDRAWN", "r-DISMISSED", "r-RESOLVED", "r-IN_PROGRESS", "r-VALIDATED",
                "r-REPORTED");
        for (JsonNode item : read(all.getResponse().getContentAsString()).get("items")) {
            assertThat(item.get("description").asText()).isEqualTo(TEXT);
            assertThat(item.get("reportedByEmail").asText()).isEqualTo(ANA + "@konradlorenz.edu.co");
            assertThat(item.get("reportedById").asText()).isEqualTo(ANA);
            assertThat(item.get("dismissalReason").isNull()).isEqualTo(!item.get("id").asText().equals("r-DISMISSED"));
        }
        assertThat(ids(call(M + "?status=DISMISSED"))).containsExactly("r-DISMISSED");
        assertThat(call(M + "/r-DISMISSED").getResponse().getContentAsString()).contains(REASON);
    }

    @Test
    void theQueueToValidateIsOldestFirstAndEverythingElseNewestFirstAndBothPageWithoutGaps() throws Exception {
        for (int i = 0; i < 5; i++) {
            put("q" + i, ReportStatus.REPORTED, ANA, "LIGHTING", "P2", i);
            put("v" + i, ReportStatus.VALIDATED, ANA, "LIGHTING", "P2", i);
        }
        assertThat(ids(call(M + "?status=REPORTED&limit=10"))).containsExactly("q0", "q1", "q2", "q3", "q4");
        assertThat(ids(call(M + "?status=VALIDATED&limit=10"))).containsExactly("v4", "v3", "v2", "v1", "v0");

        for (String status : List.of("REPORTED", "VALIDATED")) {
            List<String> seen = new ArrayList<>();
            String cursor = null;
            do {
                MvcResult page = call(M + "?status=" + status + "&limit=2" + (cursor == null ? "" : "&cursor=" + cursor));
                seen.addAll(ids(page));
                JsonNode next = read(page.getResponse().getContentAsString()).get("nextCursor");
                cursor = next.isNull() ? null : next.asText();
            } while (cursor != null);
            assertThat(seen).as(status).hasSize(5).doesNotHaveDuplicates();
        }
    }

    /** Five reports in one instant: the cursor's second branch (same time, then the id) is the one that pages. */
    @Test
    void reportsThatShareAnInstantPageInAnExactOrderWithNoGapAndNoRepeat() throws Exception {
        for (String id : List.of("t3", "t1", "t5", "t2", "t4")) {
            put(id, ReportStatus.REPORTED, ANA, "LIGHTING", "P2", 0);
            put("v" + id.substring(1), ReportStatus.VALIDATED, ANA, "LIGHTING", "P2", 0);
        }
        assertThat(walk(M + "?status=REPORTED", 2)).as("the queue, oldest first, ties by id ascending")
                .containsExactly("t1", "t2", "t3", "t4", "t5");
        assertThat(walk(M + "?status=VALIDATED", 2)).as("newest first, ties by id descending")
                .containsExactly("v5", "v4", "v3", "v2", "v1");
        assertThat(walk(M, 3)).as("no state").hasSize(10).doesNotHaveDuplicates();
    }

    private List<String> walk(String url, int limit) throws Exception {
        List<String> seen = new ArrayList<>();
        String cursor = null;
        String join = url.contains("?") ? "&" : "?";
        do {
            MvcResult page = call(url + join + "limit=" + limit + (cursor == null ? "" : "&cursor=" + cursor));
            assertThat(page.getResponse().getStatus()).isEqualTo(200);
            seen.addAll(ids(page));
            JsonNode next = read(page.getResponse().getContentAsString()).get("nextCursor");
            cursor = next.isNull() ? null : next.asText();
        } while (cursor != null);
        return seen;
    }

    @Test
    void theFiltersApplyAndACursorOfAnotherFilterOrAnotherListIsA400() throws Exception {
        put("a", ReportStatus.VALIDATED, ANA, "LIGHTING", "P2", 1);
        put("b", ReportStatus.VALIDATED, ANA, "ELEVATOR", "P1", 2);
        put("c", ReportStatus.VALIDATED, ANA, "LIGHTING", "P1", 3);

        assertThat(ids(call(M + "?categoryCode=LIGHTING"))).containsExactly("c", "a");
        assertThat(ids(call(M + "?buildingCode=EC&floorCode=P1"))).containsExactly("c", "b");
        String cursor = read(call(M + "?limit=1").getResponse().getContentAsString()).get("nextCursor").asText();
        assertThat(call(M + "?limit=1&cursor=" + cursor).getResponse().getStatus()).isEqualTo(200);
        assertThat(call(M + "?limit=1&categoryCode=LIGHTING&cursor=" + cursor).getResponse().getStatus()).isEqualTo(400);
        assertThat(call(M + "?limit=1&status=VALIDATED&cursor=" + cursor).getResponse().getStatus()).isEqualTo(400);
        assertThat(mockMvc.perform(get("/api/damage-reports/reports?limit=1&cursor=" + cursor).with(student(ANA)))
                .andReturn().getResponse().getStatus()).as("a member's list refuses it").isEqualTo(400);
    }

    @ParameterizedTest
    @ValueSource(strings = {"status=NOPE", "status=reported", "status=RESOLVED%7Cx", "categoryCode=NOPE",
            "categoryCode=LIGHTING%7C", "floorCode=P2", "buildingCode=EC&spaceCode=201", "buildingCode=EC%2F..",
            "limit=0", "limit=51", "cursor=a.b", "cursor=garbage"})
    void anInvalidFilterIsA400(String query) throws Exception {
        assertThat(call(M + "?" + query).getResponse().getStatus()).as(query).isEqualTo(400);
    }

    @Test
    void theHistoryIsOldestFirstAndKeepsAStableOrderWhenEventsShareAMillisecond() throws Exception {
        put("r1", ReportStatus.DISMISSED, ANA, "LIGHTING", "P2", 0);
        // Ids that sort against the life of the report, and one instant for the three events.
        mongoTemplate.insert(new StoredReportEvent("a-dismissed", "r1", EventType.DISMISSED, T0.plusSeconds(60), MAINT,
                ReportStatus.VALIDATED, ReportStatus.DISMISSED, REASON));
        mongoTemplate.insert(new StoredReportEvent("b-validated", "r1", EventType.VALIDATED, T0.plusSeconds(60), MAINT,
                ReportStatus.REPORTED, ReportStatus.VALIDATED, null));
        mongoTemplate.insert(new StoredReportEvent("z-reported", "r1", EventType.REPORTED, T0, ANA, null,
                ReportStatus.REPORTED, null));

        for (int i = 0; i < 3; i++) {
            JsonNode history = read(call(M + "/r1/history").getResponse().getContentAsString());
            assertThat(history.get("reportId").asText()).isEqualTo("r1");
            List<String> types = new ArrayList<>();
            history.get("events").forEach(e -> types.add(e.get("type").asText()));
            assertThat(types).containsExactly("REPORTED", "VALIDATED", "DISMISSED");
            JsonNode last = history.get("events").get(2);
            assertThat(last.get("actorId").asText()).isEqualTo(MAINT);
            assertThat(last.get("fromStatus").asText()).isEqualTo("VALIDATED");
            assertThat(last.get("toStatus").asText()).isEqualTo("DISMISSED");
            assertThat(last.get("reason").asText()).isEqualTo(REASON);
        }
    }

    @Test
    void onlyMaintenanceReadsAndAnUnknownIdIsA404() throws Exception {
        put("r1", ReportStatus.REPORTED, ANA, "LIGHTING", "P2", 0);

        for (RequestPostProcessor who : List.of(student(ANA), student(LUIS), caller("p-1", "ROLE_PROFESSOR"),
                caller("a-1", "ROLE_ADMIN"), caller("g-1", "ROLE_GUEST"))) {
            for (String url : List.of(M, M + "/r1", M + "/r1/history")) {
                assertThat(mockMvc.perform(get(url).with(who)).andReturn().getResponse().getStatus()).as(url)
                        .isEqualTo(403);
            }
        }
        assertThat(mockMvc.perform(get(M)).andReturn().getResponse().getStatus()).isEqualTo(401);
        assertThat(call(M + "/nothing").getResponse().getStatus()).isEqualTo(404);
        assertThat(call(M + "/nothing/history").getResponse().getStatus()).isEqualTo(404);
        assertThat(call(M + "/r1").getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void noMemberRouteEverShowsWhoMovedOrWhoSent() throws Exception {
        put("r1", ReportStatus.VALIDATED, ANA, "LIGHTING", "P2", 0);
        mongoTemplate.insert(new StoredReportEvent("e1", "r1", EventType.VALIDATED, T0, MAINT, ReportStatus.REPORTED,
                ReportStatus.VALIDATED, null));

        for (String url : List.of("/api/damage-reports/reports", "/api/damage-reports/reports/r1",
                "/api/damage-reports/me/reports")) {
            String body = mockMvc.perform(get(url).with(student(ANA))).andReturn().getResponse().getContentAsString()
                    + mockMvc.perform(get(url).with(student(LUIS))).andReturn().getResponse().getContentAsString();
            assertThat(body).as(url).doesNotContain(MAINT).doesNotContain("actorId").doesNotContain("reportedBy")
                    .doesNotContain("konradlorenz.edu.co");
        }
    }
}
