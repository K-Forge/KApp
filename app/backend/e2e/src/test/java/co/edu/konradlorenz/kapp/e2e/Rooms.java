package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;

/** The step from a class to its room on the map, the same for whoever has classes. */
final class Rooms {

    private Rooms() {}

    /** Finds the room the timetable names in the map of its building, and opens it. */
    static void open(Session who, String building, String room) {
        Answer found = Api.get("/api/map/spaces/search?q=" + enc(room) + "&buildingCode=" + enc(building), who.accessToken());
        Api.expect(found, 200, "searching the map for the room of a class");
        JsonNode space = null;
        for (JsonNode candidate : found.json().path("content")) {
            if (room.equals(candidate.path("doorCode").asText()) && building.equals(candidate.path("buildingCode").asText())) {
                space = candidate;
            }
        }
        if (space == null) {
            fail("The timetable puts a class in room '" + room + "' of building '" + building + "' and the map has no space with that door code there");
        }
        Answer detail = Api.get("/api/map/spaces/" + enc(space.path("code").asText()) + "?buildingCode=" + enc(building), who.accessToken());
        Api.expect(detail, 200, "opening the space of the class's room");
        assertFalse(detail.json().path("floor").isMissingNode(), "The space's answer must carry its floor");
        assertFalse(detail.json().path("building").isMissingNode(), "The space's answer must carry its building");
    }

    private static String enc(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
