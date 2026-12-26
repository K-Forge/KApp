package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.test.web.servlet.MvcResult;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

/** What a member reads: the public list, their own, and one report. The text and the author stay where they belong. */
class ListReportsTest extends AbstractReportTest {

    private static final String PATH = "/api/damage-reports/reports";
    private static final String MINE = "/api/damage-reports/me/reports";
    private static final String SECRET = "Texto que nadie mas que su autor debe leer antes de validar.";
    private static final Instant T0 = Instant.parse("2026-12-20T10:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private StoredReport put(String id, ReportStatus status, String author, String floor, String space, int minute) {
        StoredReport report = new StoredReport(id, "LIGHTING", SECRET, "EC", "Edificio Central", floor,
                floor == null ? null : "Piso " + floor.substring(1), space, space == null ? null : "Aula " + space,
                "2026-12-20", status, author, author + "@konradlorenz.edu.co", T0.plusSeconds(60L * minute),
                T0.plusSeconds(60L * minute), 1, null);
        return mongoTemplate.insert(report);
    }

    private MvcResult call(String user, String url) throws Exception {
        return mockMvc.perform(get(url).with(student(user))).andReturn();
    }

    private List<String> ids(String body) throws Exception {
        List<String> ids = new ArrayList<>();
        read(body).get("items").forEach(i -> ids.add(i.get("id").asText()));
        return ids;
    }

    @Test
    void theTextIsTheAuthorsAloneUntilValidationAndNobodysAuthorOrEmailIsEverShown() throws Exception {
        for (ReportStatus status : ReportStatus.values()) {
            put("r-" + status, status, ANA, "P2", null, status.ordinal());
        }

        String others = call(LUIS, PATH + "?status=REPORTED").getResponse().getContentAsString();
        JsonNode reported = read(others).get("items").get(0);
        assertThat(reported.get("id").asText()).isEqualTo("r-REPORTED");
        assertThat(reported.get("description").isNull()).isTrue();
        assertThat(reported.get("mine").asBoolean()).isFalse();

        for (ReportStatus status : List.of(ReportStatus.VALIDATED, ReportStatus.IN_PROGRESS, ReportStatus.RESOLVED)) {
            String body = call(LUIS, PATH + "?status=" + status).getResponse().getContentAsString();
            assertThat(read(body).get("items").get(0).get("description").asText()).as(status.name()).isEqualTo(SECRET);
        }

        String mine = call(ANA, PATH + "?status=REPORTED").getResponse().getContentAsString();
        assertThat(read(mine).get("items").get(0).get("description").asText()).isEqualTo(SECRET);
        assertThat(read(mine).get("items").get(0).get("mine").asBoolean()).isTrue();

        // The whole answer of every member route, read as text: no e-mail, no account id, no field about the author.
        List<String> urls = List.of(PATH, PATH + "?status=REPORTED", PATH + "?status=RESOLVED", PATH + "/r-REPORTED",
                PATH + "/r-VALIDATED", MINE);
        for (String url : urls) {
            String body = call(LUIS, url).getResponse().getContentAsString() + call(ANA, url).getResponse().getContentAsString();
            assertThat(body).as(url).doesNotContain("konradlorenz.edu.co").doesNotContain(ANA)
                    .doesNotContain("reportedBy").doesNotContain("openKey");
        }
        String forLuis = call(LUIS, PATH + "/r-REPORTED").getResponse().getContentAsString();
        assertThat(forLuis).doesNotContain(SECRET);
    }

    @Test
    void aDismissedOrWithdrawnReportOfAnotherIsNeverVisibleNotByStatusNotByIdNotInAnyList() throws Exception {
        put("r-open", ReportStatus.VALIDATED, ANA, "P2", null, 1);
        put("r-dismissed", ReportStatus.DISMISSED, ANA, "P2", null, 2);
        put("r-withdrawn", ReportStatus.WITHDRAWN, ANA, "P2", null, 3);

        assertThat(ids(call(LUIS, PATH).getResponse().getContentAsString())).containsExactly("r-open");
        for (String status : List.of("DISMISSED", "WITHDRAWN", "NOPE")) {
            assertThat(call(LUIS, PATH + "?status=" + status).getResponse().getStatus()).as(status).isEqualTo(400);
        }
        for (String id : List.of("r-dismissed", "r-withdrawn", "does-not-exist")) {
            MvcResult other = call(LUIS, PATH + "/" + id);
            assertThat(other.getResponse().getStatus()).as(id).isEqualTo(404);
            assertThat(other.getResponse().getContentAsString()).doesNotContain(SECRET);
        }
        // Their author reads them, in the own list and by id.
        assertThat(ids(call(ANA, MINE).getResponse().getContentAsString()))
                .containsExactly("r-withdrawn", "r-dismissed", "r-open");
        assertThat(call(ANA, PATH + "/r-dismissed").getResponse().getStatus()).isEqualTo(200);
        assertThat(ids(call(ANA, MINE + "?status=DISMISSED").getResponse().getContentAsString()))
                .containsExactly("r-dismissed");
        // And the own list is the caller's alone.
        assertThat(ids(call(LUIS, MINE).getResponse().getContentAsString())).isEmpty();
    }

    @Test
    void withoutAStatusTheOpenOnesAreListedNewestFirstAndResolvedOnlyWhenAsked() throws Exception {
        put("a", ReportStatus.REPORTED, ANA, "P2", null, 1);
        put("b", ReportStatus.IN_PROGRESS, LUIS, "P2", null, 2);
        put("c", ReportStatus.RESOLVED, LUIS, "P2", null, 3);
        put("d", ReportStatus.VALIDATED, LUIS, "P2", null, 4);

        assertThat(ids(call(ANA, PATH).getResponse().getContentAsString())).containsExactly("d", "b", "a");
        assertThat(ids(call(ANA, PATH + "?status=RESOLVED").getResponse().getContentAsString())).containsExactly("c");
        assertThat(ids(call(ANA, PATH + "?categoryCode=ELEVATOR").getResponse().getContentAsString())).isEmpty();
    }

    @Test
    void thePlaceFiltersReturnWhatIsAtOrBelowThePlaceAndNeedTheLevelAbove() throws Exception {
        put("building", ReportStatus.VALIDATED, ANA, null, null, 1);
        put("floor", ReportStatus.VALIDATED, ANA, "P2", null, 2);
        put("otherFloor", ReportStatus.VALIDATED, ANA, "P1", null, 3);
        put("room", ReportStatus.VALIDATED, ANA, "P2", "201", 4);

        assertThat(ids(call(LUIS, PATH + "?buildingCode=EC").getResponse().getContentAsString()))
                .containsExactly("room", "otherFloor", "floor", "building");
        assertThat(ids(call(LUIS, PATH + "?buildingCode=EC&floorCode=P2").getResponse().getContentAsString()))
                .containsExactly("room", "floor");
        assertThat(ids(call(LUIS, PATH + "?buildingCode=EC&floorCode=P2&spaceCode=201").getResponse().getContentAsString()))
                .containsExactly("room");
        assertThat(ids(call(LUIS, PATH + "?buildingCode=CPC1").getResponse().getContentAsString())).isEmpty();
        assertThat(call(LUIS, PATH + "?floorCode=P2").getResponse().getStatus()).isEqualTo(400);
        assertThat(call(LUIS, PATH + "?buildingCode=EC&spaceCode=201").getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void pagesFollowEachOtherWithNoRepeatAndNoGapAndANewReportDoesNotShiftThem() throws Exception {
        for (int i = 0; i < 5; i++) {
            put("p" + i, ReportStatus.VALIDATED, ANA, "P2", null, i);
        }
        MvcResult first = call(LUIS, PATH + "?limit=2");
        JsonNode firstPage = read(first.getResponse().getContentAsString());
        assertThat(ids(first.getResponse().getContentAsString())).containsExactly("p4", "p3");

        put("late", ReportStatus.VALIDATED, ANA, "P2", null, 60); // newer than everything: not in the next page
        String cursor = firstPage.get("nextCursor").asText();
        MvcResult second = call(LUIS, PATH + "?limit=2&cursor=" + cursor);
        assertThat(ids(second.getResponse().getContentAsString())).containsExactly("p2", "p1");
        String cursor2 = read(second.getResponse().getContentAsString()).get("nextCursor").asText();
        MvcResult third = call(LUIS, PATH + "?limit=2&cursor=" + cursor2);
        assertThat(ids(third.getResponse().getContentAsString())).containsExactly("p0");
        assertThat(read(third.getResponse().getContentAsString()).get("nextCursor").isNull()).isTrue();
    }

    @Test
    void aCursorOfAnotherFilterOrOfAnotherListIsA400AndGarbageToo() throws Exception {
        for (int i = 0; i < 3; i++) {
            put("q" + i, ReportStatus.VALIDATED, ANA, "P2", null, i);
        }
        String cursor = read(call(ANA, PATH + "?limit=1").getResponse().getContentAsString()).get("nextCursor").asText();

        assertThat(call(ANA, PATH + "?limit=1&cursor=" + cursor).getResponse().getStatus()).isEqualTo(200);
        for (String other : List.of("&categoryCode=LIGHTING", "&buildingCode=EC", "&status=VALIDATED",
                "&buildingCode=EC&floorCode=P2")) {
            assertThat(call(ANA, PATH + "?limit=1&cursor=" + cursor + other).getResponse().getStatus())
                    .as(other).isEqualTo(400);
        }
        assertThat(call(ANA, MINE + "?limit=1&cursor=" + cursor).getResponse().getStatus()).isEqualTo(400);
        assertThat(call(ANA, PATH + "?cursor=not-a-cursor").getResponse().getStatus()).isEqualTo(400);

        String mineCursor = read(call(ANA, MINE + "?limit=1").getResponse().getContentAsString()).get("nextCursor").asText();
        assertThat(call(ANA, PATH + "?limit=1&cursor=" + mineCursor).getResponse().getStatus()).isEqualTo(400);
        assertThat(call(ANA, MINE + "?limit=1&cursor=" + mineCursor + "&status=VALIDATED").getResponse().getStatus())
                .isEqualTo(400);
    }

    @Test
    void theCursorKeepsItsSizeWithRealIdsAndEveryFilterAtItsLimit() throws Exception {
        String category = "DOORS_WINDOWS"; // a real code: an unknown category is a 400
        String building = "B".repeat(20);
        String floor = "F".repeat(20);
        String space = "S".repeat(40);
        for (int i = 0; i < 3; i++) {
            mongoTemplate.insert(new StoredReport(java.util.UUID.randomUUID().toString(), category, SECRET, building,
                    "Edificio", floor, "Piso", space, "Espacio", "2026-12-20", ReportStatus.RESOLVED, ANA,
                    ANA + "@konradlorenz.edu.co", T0.plusSeconds(i), T0.plusSeconds(i), 1, null));
        }
        String url = PATH + "?limit=1&status=RESOLVED&categoryCode=" + category + "&buildingCode=" + building
                + "&floorCode=" + floor + "&spaceCode=" + space;
        JsonNode first = read(call(LUIS, url).getResponse().getContentAsString());
        String cursor = first.get("nextCursor").asText();

        assertThat(cursor.length()).isLessThanOrEqualTo(200);
        MvcResult second = call(LUIS, url + "&cursor=" + cursor);
        assertThat(second.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(second.getResponse().getContentAsString()).get("items")).hasSize(1);
        assertThat(read(second.getResponse().getContentAsString()).get("items").get(0).get("id").asText())
                .isNotEqualTo(first.get("items").get(0).get("id").asText());
    }

    @ParameterizedTest
    @ValueSource(strings = {"status=RESOLVED%7Cx", "categoryCode=LIGHTING%7C", "buildingCode=EC%7C", "buildingCode=EC&floorCode=P2%7Cx",
            "buildingCode=EC&floorCode=P2&spaceCode=a%7Cb", "categoryCode=light", "buildingCode=EC%2F..", "cursor=a.b"})
    void aFilterThatIsNotOfItsKindIsA400(String query) throws Exception {
        assertThat(call(ANA, PATH + "?" + query).getResponse().getStatus()).as(query).isEqualTo(400);
    }

    @Test
    void someoneElsesCursorNeverWidensWhatTheCallerReads() throws Exception {
        put("ana1", ReportStatus.WITHDRAWN, ANA, "P2", null, 1);
        put("ana2", ReportStatus.WITHDRAWN, ANA, "P2", null, 2);
        put("luis1", ReportStatus.WITHDRAWN, LUIS, "P2", null, 3);
        put("luis2", ReportStatus.WITHDRAWN, LUIS, "P2", null, 4);

        String anaCursor = read(call(ANA, MINE + "?limit=1").getResponse().getContentAsString()).get("nextCursor").asText();
        // The same list with Ana's cursor, asked by Luis: his reports only.
        assertThat(ids(call(LUIS, MINE + "?limit=5&cursor=" + anaCursor).getResponse().getContentAsString()))
                .allMatch(id -> id.startsWith("luis"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"limit=0", "limit=51", "limit=abc"})
    void aLimitOutOfRangeIsA400(String query) throws Exception {
        assertThat(call(ANA, PATH + "?" + query).getResponse().getStatus()).isEqualTo(400);
        assertThat(call(ANA, MINE + "?" + query).getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void anEmptyListIsA200WithNoItemsAndAnUnknownIdIsA404() throws Exception {
        MvcResult empty = call(ANA, PATH);
        assertThat(empty.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(empty.getResponse().getContentAsString()).get("items")).isEmpty();
        assertThat(call(ANA, PATH + "/nothing").getResponse().getStatus()).isEqualTo(404);
    }
}
