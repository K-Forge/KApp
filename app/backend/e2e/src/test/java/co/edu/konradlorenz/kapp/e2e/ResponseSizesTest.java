package co.edu.konradlorenz.kapp.e2e;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import com.fasterxml.jackson.databind.JsonNode;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.GZIPOutputStream;
import org.junit.jupiter.api.Test;

/**
 * Not an assertion about the code: it writes into the log how big the largest answers a phone asks for are, and what
 * they weigh gzipped, so that a decision about compressing at the public edge is made on numbers. Only sizes and the
 * routes' names are printed.
 */
class ResponseSizesTest {

    private static int gzipped(String text) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (GZIPOutputStream gzip = new GZIPOutputStream(out)) {
            gzip.write(text.getBytes(StandardCharsets.UTF_8));
        }
        return out.size();
    }

    private static void show(String name, Answer answer) throws IOException {
        int raw = answer.raw().getBytes(StandardCharsets.UTF_8).length;
        System.out.println("ResponseSizesTest " + name + ": status " + answer.status() + ", " + raw + " bytes, "
                + gzipped(answer.raw()) + " gzipped");
    }

    @Test
    void theBiggestAnswersAPhoneAsksFor() throws IOException {
        Stack.awaitReady();
        Api.Session student = Api.signIn("estudiante");
        String token = student.accessToken();
        List<String> routes = new ArrayList<>(List.of("/api/semaphore/me", "/api/semaphore/me/summary",
                "/api/semaphore/me/eligible", "/api/semaphore/me/plans", "/api/schedule/me", "/api/schedule/me/week",
                "/api/map/buildings", "/api/map/space-types", "/api/lost-and-found/categories"));
        Answer me = Api.get("/api/semaphore/me", token);
        String pensum = me.json().path("pensumCode").asText();
        if (!pensum.isBlank()) {
            routes.add("/api/catalog/pensums/" + pensum);
            routes.add("/api/catalog/pensums/" + pensum + "/electives");
        }
        for (String route : routes) {
            show(route.replace(pensum.isBlank() ? "\u0000" : pensum, "{pensumCode}"), Api.get(route, token));
        }
        // A floor of the central building: the plan with its shapes, the largest of the map's answers.
        Answer buildings = Api.get("/api/map/buildings", token);
        String building = null;
        String floor = null;
        for (JsonNode item : buildings.json()) {
            JsonNode floors = item.path("floors");
            if (floors.isArray() && floors.size() > 0) {
                building = item.path("code").asText();
                floor = floors.get(0).isTextual() ? floors.get(0).asText() : floors.get(0).path("code").asText();
                break;
            }
        }
        if (building != null && !floor.isBlank()) {
            show("/api/map/buildings/{code}/floors/{floorCode}", Api.get("/api/map/buildings/" + building + "/floors/" + floor, token));
        } else {
            System.out.println("ResponseSizesTest no floor found in the buildings' answer");
        }
    }
}
