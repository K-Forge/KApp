package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * Somebody of the administrative staff: the profile and the map are theirs.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class StaffJourneyTest {

    private Session staff;

    @BeforeAll
    void signIn() {
        staff = People.given(Api.signIn("administrativo"), "personal", "ROLE_STAFF", null);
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
        Answer found = Api.get("/api/map/spaces/search?q=a", staff.accessToken());
        Api.expect(found, 200, "searching the map");
        JsonNode space = found.json().path("content").path(0);
        assertFalse(space.path("code").asText().isEmpty(), "The search finds a space");
        Api.expect(Api.get("/api/map/spaces/" + enc(space.path("code").asText()) + "?buildingCode="
                + enc(space.path("buildingCode").asText()), staff.accessToken()), 200, "opening that space");
    }

    private static String enc(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
