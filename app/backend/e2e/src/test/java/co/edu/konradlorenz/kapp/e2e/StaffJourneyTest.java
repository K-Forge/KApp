package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * Somebody of the administrative staff: the profile and the map are theirs; classes and the administrator's desk
 * are not. Every refusal is asked next to the same request by whoever may make it.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class StaffJourneyTest {

    private Session staff;
    private Session student;
    private Session admin;

    @BeforeAll
    void signIn() {
        admin = Api.signIn("administrativo");
        staff = People.given(admin, "personal", "ROLE_STAFF", null);
        student = Api.signIn("estudiante");
    }

    @Test
    void signsInAsStaffAndReadsTheirOwnProfile() {
        assertTrue(staff.has("ROLE_STAFF"), "The token must carry ROLE_STAFF");
        assertFalse(staff.has("ROLE_ADMIN"));
        assertFalse(staff.has("ROLE_STUDENT"));
        Answer me = Api.get("/api/users/me", staff.accessToken());
        Api.expect(me, 200, "the staff member reading their profile");
    }

    @Test
    void walksTheMapFromABuildingToOneOfItsRooms() {
        Answer buildings = Api.get("/api/map/buildings", staff.accessToken());
        Api.expect(buildings, 200, "listing the buildings");
        assertTrue(buildings.json().size() > 0, "The map has buildings");
        Answer found = Api.get("/api/map/spaces/search?q=au", staff.accessToken());
        Api.expect(found, 200, "searching the map");
        JsonNode space = found.json().path("content").path(0);
        assertFalse(space.path("code").asText().isEmpty(), "The search finds a space");
        Api.expect(Api.get("/api/map/spaces/" + enc(space.path("code").asText()) + "?buildingCode="
                + enc(space.path("buildingCode").asText()), staff.accessToken()), 200, "opening that space");
    }

    @Test
    void theyTakeAndTeachNoClasses() {
        for (String path : List.of("/api/semaphore/me", "/api/semaphore/me/plans", "/api/schedule/me",
                "/api/schedule/me/week")) {
            Api.expect(Api.get(path, student.accessToken()), 200, "a student asking " + path);
            Api.expect(Api.get(path, staff.accessToken()), 403, "a staff member asking " + path);
        }
    }

    @Test
    void theAdministratorsDeskIsNotTheirs() {
        AdminDesk.refuses(staff, admin);
    }

    private static String enc(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
