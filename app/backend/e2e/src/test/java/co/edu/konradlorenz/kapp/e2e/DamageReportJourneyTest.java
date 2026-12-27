package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * A damage report from the person who sends it to the day it is fixed: somebody else says it affects them too, and
 * Maintenance validates, starts and resolves it.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class DamageReportJourneyTest {

    private static final String BASE = "/api/damage-reports";
    private static final String DESK = BASE + "/maintenance/reports";

    private Session admin;
    private Session author;
    private Session neighbour;
    private Session maintenance;
    private String reportId;

    @BeforeAll
    void signIn() {
        admin = Api.signIn("administrativo");
        // Not the two students OwnershipTest watches: Maintenance's moves send notices, some time later, to whoever
        // is on a report.
        author = Api.signIn("profesor");
        neighbour = People.given(admin, "personal", "ROLE_STAFF", null);
        maintenance = People.given(admin, "mantenimiento", "ROLE_STAFF", "ROLE_MAINTENANCE");
    }

    @Test
    @Order(1)
    void aReportIsReadByItsAuthorAndASecondPersonJoinsIt() {
        reportId = report(author, "P1");
        Answer seen = Api.get(BASE + "/reports/" + reportId, neighbour.accessToken());
        Api.expect(seen, 200, "another member reading the report");
        assertTrue(seen.json().path("description").isNull(), "the text is not theirs to read yet");
        assertFalse(seen.json().path("mine").asBoolean());
        Answer joined = Api.put(BASE + "/reports/" + reportId + "/affected", neighbour.accessToken(), null);
        Api.expect(joined, 200, "saying it affects them too");
        assertEquals(2, joined.json().path("affectedCount").asInt(), "the author and the one who joined");
    }

    @Test
    @Order(2)
    void maintenanceValidatesStartsAndResolvesIt() {
        assertNotNull(reportId, "no report from the step before");
        move(reportId, "validate", "VALIDATED");
        Answer seen = Api.get(BASE + "/reports/" + reportId, neighbour.accessToken());
        assertFalse(seen.json().path("description").isNull(), "once validated everybody reads it");
        move(reportId, "start", "IN_PROGRESS");
        move(reportId, "resolve", "RESOLVED");
        Api.expect(Api.post(DESK + "/" + reportId + "/start", maintenance.accessToken(), null), 409, "starting a resolved report");
    }

    /** A report of `who` on a floor of its own, so that it is not taken for one already open. */
    private static String report(Session who, String floor) {
        Answer categories = Api.get(BASE + "/categories", who.accessToken());
        String category = categories.json().path("items").path(0).path("code").asText();
        Answer made = Api.post(BASE + "/reports", who.accessToken(), "{\"categoryCode\":\"" + category
                + "\",\"description\":\"Una lampara del pasillo lleva dias apagada.\","
                + "\"place\":{\"buildingCode\":\"EC\",\"floorCode\":\"" + floor + "\"}}");
        Api.expect(made, 201, "making a report on " + floor);
        return made.json().path("id").asText();
    }

    private void move(String report, String move, String status) {
        Answer moved = Api.post(DESK + "/" + report + "/" + move, maintenance.accessToken(), null);
        Api.expect(moved, 200, "Maintenance asking to " + move);
        assertEquals(status, moved.json().path("status").asText());
    }
}
