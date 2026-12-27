package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.File;
import java.io.IOException;
import java.net.Socket;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/**
 * What a caller outside gets through the public edge. Runs only when {@code KAPP_E2E_EDGE} names the edge's address
 * (CI starts it next to the stack); with no edge there is nothing to ask and the tests are skipped.
 *
 * <p>Every failure message here is a count or a route's index: the log is public.
 */
class EdgeTest {

    private static final String NO_SUCH_ROUTE = "No such route";
    private static final String ANY_ID = "EC-101";
    private static final String EDGE = System.getenv("KAPP_E2E_EDGE");

    private static JsonNode routes;

    @BeforeAll
    static void readTheRoutes() throws IOException {
        assumeTrue(EDGE != null && !EDGE.isBlank(), "no edge to ask: KAPP_E2E_EDGE is not set");
        Stack.awaitReady();
        routes = new ObjectMapper().readTree(new File(System.getenv().getOrDefault("KAPP_E2E_EDGE_ROUTES",
                "../edge/routes.json"))).path("operations");
    }

    private static Answer ask(String method, String path, String token, String body) {
        return Api.sendTo(EDGE.replaceAll("/+$", ""), method, path, token, body, "application/json");
    }

    /** The edge's own words, which no service uses: an answer that has one of them did not come from a service. */
    private static boolean edgeRefused(Answer answer) {
        return answer.raw().contains(NO_SUCH_ROUTE) || answer.raw().contains("does not take that method")
                || answer.raw().contains("The request could not be read") || answer.raw().contains("The request is too large")
                || answer.raw().contains("The request took too long");
    }

    @Test
    void aRouteOfThePhonesGoesThrough() {
        Api.Session student = Api.signIn("estudiante");
        Answer me = ask("GET", "/api/users/me", student.accessToken(), null);
        assertEquals(200, me.status(), "the student's own profile through the edge");
        assertTrue(!edgeRefused(ask("GET", "/api/map/spaces/search?q=a", student.accessToken(), null)),
                "a search through the edge");
        assertTrue(!edgeRefused(ask("GET", "/api/map/spaces/" + ANY_ID, student.accessToken(), null)),
                "a space by code through the edge");
    }

    @Test
    void everyOperationOfThePhonesIsAnsweredByAService() {
        Api.Session student = Api.signIn("estudiante");
        List<String> shut = new ArrayList<>();
        int checked = 0;
        for (var entry : (Iterable<java.util.Map.Entry<String, JsonNode>>) routes::fields) {
            if (!entry.getValue().path("access").asText().equals("phone")) {
                continue;
            }
            checked++;
            String[] parts = entry.getKey().split(" ", 2);
            // A campus is a name, not an id: the edge lets no '-' into it.
            String path = parts[1].replace("{campus}", "Nowhere").replaceAll("\\{[^}]+}", "edge-test-nothing");
            boolean writes = !parts[0].equals("GET") && !parts[0].equals("DELETE");
            Answer answer = ask(parts[0], path, student.accessToken(), writes ? "{}" : null);
            if (edgeRefused(answer) || answer.status() == 413 || answer.status() == 502) {
                shut.add("p" + checked);
            }
        }
        assertEquals(43, checked, "the phones' routes in routes.json");
        assertTrue(shut.isEmpty(), shut.size() + " route(s) of the phones were answered by the edge itself; positions " + shut);
    }

    @Test
    void whatIsNotForThePhonesAnswersTheSameAsWhatDoesNotExist() {
        Api.Session admin = Api.signIn("administrativo");
        List<String> opened = new ArrayList<>();
        int checked = 0;
        for (var entry : (Iterable<java.util.Map.Entry<String, JsonNode>>) routes::fields) {
            if (!entry.getValue().path("access").asText().equals("excluded")) {
                continue;
            }
            checked++;
            String[] parts = entry.getKey().split(" ", 2);
            String path = parts[1].replaceAll("\\{[^}]+}", ANY_ID);
            Answer answer = ask(parts[0], path, admin.accessToken(), parts[0].equals("GET") || parts[0].equals("DELETE") ? null : "{}");
            if (!edgeRefused(answer) || (answer.status() != 404 && answer.status() != 405)) {
                opened.add("e" + checked);
            }
        }
        assertTrue(checked > 0, "no excluded operation was read");
        assertTrue(opened.isEmpty(), opened.size() + " excluded operation(s) were not refused by the edge; positions " + opened);
        for (String path : List.of("/actuator/health", "/actuator/info", "/v3/api-docs", "/swagger-ui.html",
                "/api/not-a-route", "/internal/users", "/.well-known/jwks.json", "/", "/API/map/buildings")) {
            Answer answer = ask("GET", path, admin.accessToken(), null);
            assertTrue(answer.status() == 404 && answer.raw().contains(NO_SUCH_ROUTE), "an unlisted path answers like any other");
        }
    }

    @Test
    void aMethodTheRouteDoesNotTakeIsRefused() {
        Api.Session student = Api.signIn("estudiante");
        for (String method : List.of("DELETE", "PUT", "POST", "PATCH")) {
            Answer answer = ask(method, "/api/map/buildings", student.accessToken(), method.equals("DELETE") ? null : "{}");
            assertTrue(answer.status() == 405 || answer.status() == 404 && edgeRefused(answer),
                    "a " + method + " on a read-only route is refused by the edge");
            assertTrue(edgeRefused(answer), "and refused by the edge, not by the service");
        }
        for (String method : List.of("HEAD", "OPTIONS", "TRACE")) {
            assertEquals(405, ask(method, "/api/map/buildings", null, null).status(), method + " is not a method of any route");
        }
    }

    @Test
    void aPathThatCouldBeReadTwoWaysIsRefusedBeforeItIsCompared() throws IOException {
        List<String> cases = List.of(
                "/api/map/spaces/EC%2F101", "/api/map/spaces/EC%2f101", "/api/map/spaces/EC%5C101", "/api/map/spaces/EC%5c101",
                "/api/map/spaces/%2e%2e", "/api/map/spaces/%2E%2E/search", "/api/map/spaces/EC%25101", "/api/map/spaces/EC%00",
                "/api/map/spaces/EC;x", "/api/map/spaces/EC\\101", "/api//map/spaces/EC-101", "//api/map/buildings",
                "/api/map/spaces//EC-101", "/api/map/./buildings", "/api/map/../map/buildings", "/api/map/buildings/..",
                "/api/map/buildings/.", "/api/map/spaces/EC%0d%0aX-A:b", "/api/map/spaces/EC-101%2F..%2F..%2Factuator");
        List<String> loose = new ArrayList<>();
        for (int i = 0; i < cases.size(); i++) {
            Raw answer = raw("GET " + cases.get(i) + " HTTP/1.1");
            // A NUL byte is one nginx refuses itself, as a bad request, before any rule of ours; both are refusals.
            boolean refused = answer.status == 404 && answer.body.contains(NO_SUCH_ROUTE)
                    || answer.status == 400 && answer.body.contains("The request could not be read");
            if (!refused) {
                // What the edge answered, in its own words: nothing of a caller or a token is in it.
                loose.add((i + 1) + ":" + answer.status + ":" + answer.body.replaceAll("\\s+", " ")
                        .substring(0, Math.min(70, answer.body.replaceAll("\\s+", " ").length())));
            }
        }
        assertTrue(loose.isEmpty(), loose.size() + " odd path(s) were not refused; positions " + loose);
    }

    @Test
    void aQueryIsDataAndIsNotRefused() throws IOException {
        Raw answer = raw("GET /api/map/spaces/search?q=a;b%2F%5C%25 HTTP/1.1");
        assertTrue(!answer.body.contains(NO_SUCH_ROUTE), "a ';' or an encoded '/' in the query reaches the route");
    }

    @Test
    void aBodyBiggerThanARouteTakesIsRefused() {
        String big = "{\"refreshToken\":\"" + "a".repeat(40 * 1024) + "\"}";
        Answer answer = ask("POST", "/auth/refresh", null, big);
        assertEquals(413, answer.status(), "a 40 KB body to a route that takes a few hundred bytes");
    }

    @Test
    void theEdgeAnswersItsOwnHealth() {
        assertEquals(200, ask("GET", "/edge-health", null, null).status());
    }

    private record Raw(int status, String body) {}

    /** The request line exactly as written, over a socket: an HTTP client would tidy a path before sending it. */
    private static Raw raw(String requestLine) throws IOException {
        URI edge = URI.create(EDGE);
        try (Socket socket = new Socket(edge.getHost(), edge.getPort())) {
            socket.setSoTimeout(10_000);
            String request = requestLine + "\r\nHost: " + edge.getHost() + "\r\nConnection: close\r\n\r\n";
            socket.getOutputStream().write(request.getBytes(StandardCharsets.ISO_8859_1));
            socket.getOutputStream().flush();
            String response = new String(socket.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
            int status = Integer.parseInt(response.substring(9, 12));
            int split = response.indexOf("\r\n\r\n");
            return new Raw(status, split < 0 ? "" : response.substring(split + 4));
        }
    }
}
