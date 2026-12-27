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
 * Maintenance validates, starts and resolves it. On the way, what only Maintenance may do is asked by the others,
 * an administrator without the permission among them, and nobody rules on their own report.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class DamageReportJourneyTest {

    private static final String BASE = "/api/damage-reports";
    private static final String DESK = BASE + "/maintenance/reports";
    private static final String REASON = "{\"reason\":\"No hay nada que arreglar en ese sitio.\"}";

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

    @Test
    @Order(3)
    void onlyMaintenanceWorksTheDesk() {
        assertNotNull(reportId, "no report from the steps before");
        for (String path : new String[] {"", "/" + reportId, "/" + reportId + "/history"}) {
            Api.expect(Api.get(DESK + path, maintenance.accessToken()), 200, "Maintenance reading the desk");
            Api.expect(Api.get(DESK + path, author.accessToken()), 403, "the author reading the desk");
            Api.expect(Api.get(DESK + path, admin.accessToken()), 403, "an administrator without the permission reading the desk");
        }
        String fresh = report(author, "P2");
        for (String move : new String[] {"validate", "start", "resolve", "dismiss"}) {
            String body = move.equals("dismiss") ? REASON : null;
            Api.expect(Api.post(DESK + "/" + fresh + "/" + move, author.accessToken(), body), 403, "the author asking to " + move);
            Api.expect(Api.post(DESK + "/" + fresh + "/" + move, admin.accessToken(), body), 403,
                    "an administrator without the permission asking to " + move);
        }
        Api.expect(Api.post(DESK + "/" + fresh + "/dismiss", maintenance.accessToken(), REASON), 200, "Maintenance dismissing it");
        Answer mine = Api.get(BASE + "/reports/" + fresh, author.accessToken());
        assertFalse(mine.json().path("dismissalReason").isNull(), "the author reads why");
        Api.expect(Api.get(BASE + "/reports/" + fresh, neighbour.accessToken()), 404, "another member reading a dismissed report");
    }

    @Test
    @Order(4)
    void nobodyRulesOnTheirOwnReport() {
        String own = report(maintenance, "P3");
        Api.expect(Api.post(DESK + "/" + own + "/validate", maintenance.accessToken(), null), 409, "validating one's own report");
        Api.expect(Api.post(DESK + "/" + own + "/dismiss", maintenance.accessToken(), REASON), 409, "dismissing one's own report");
    }

    @Test
    @Order(5)
    void onlyTheAuthorTakesAReportBackAndOnlyWhileNobodyJoined() {
        String alone = report(author, "P4");
        Api.expect(Api.post(BASE + "/reports/" + alone + "/withdraw", neighbour.accessToken(), null), 404,
                "another person withdrawing it");
        Api.expect(Api.put(BASE + "/reports/" + alone + "/affected", neighbour.accessToken(), null), 200, "somebody joining it");
        Api.expect(Api.post(BASE + "/reports/" + alone + "/withdraw", author.accessToken(), null), 409,
                "withdrawing what somebody joined");
        Api.expect(Api.delete(BASE + "/reports/" + alone + "/affected", neighbour.accessToken()), 200, "leaving it again");
        Api.expect(Api.post(BASE + "/reports/" + alone + "/withdraw", author.accessToken(), null), 200, "the author withdrawing it");
        Api.expect(Api.get(BASE + "/reports/" + alone, neighbour.accessToken()), 404, "another member reading a withdrawn report");
        Answer theirs = Api.get(BASE + "/me/reports", neighbour.accessToken());
        Api.expect(theirs, 200, "the other member listing their own reports");
        assertFalse(theirs.raw().contains(alone), "nor is it among their own");
        assertTrue(Api.get(BASE + "/me/reports", author.accessToken()).raw().contains(alone), "it stays in the author's");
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
