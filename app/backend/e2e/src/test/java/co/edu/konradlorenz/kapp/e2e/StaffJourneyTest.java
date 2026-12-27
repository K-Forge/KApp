package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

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
        // A numbered room of one of those buildings, and then the step a person takes: search it and open it.
        for (JsonNode building : buildings.json()) {
            String code = building.path("code").asText();
            Answer spaces = Api.get("/api/map/spaces/search?size=100&buildingCode=" + enc(code), staff.accessToken());
            Api.expect(spaces, 200, "listing the spaces of a building");
            for (JsonNode space : spaces.json().path("content")) {
                String door = space.path("doorCode").asText("");
                if (door.matches("[0-9]{3,}")) {
                    Rooms.open(staff, code, door);
                    return;
                }
            }
        }
        fail("No building of the map has a numbered room");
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
