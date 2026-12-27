package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.GZIPInputStream;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/**
 * The campus's ground through the public edge (Inicio's map): the one route whose parameter is a name with a space,
 * and the one answer the edge compresses. Runs only when {@code KAPP_E2E_EDGE} names the edge's address.
 */
class EdgeGroundTest {

    private static final String EDGE = System.getenv("KAPP_E2E_EDGE");
    private static final String GROUND = "/api/map/campuses/Sede%20Principal/ground";
    private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();

    @BeforeAll
    static void thereIsAnEdge() {
        assumeTrue(EDGE != null && !EDGE.isBlank(), "no edge to ask: KAPP_E2E_EDGE is not set");
        Stack.awaitReady();
    }

    /** The bytes as they came: this client does not decompress on its own. */
    private static HttpResponse<byte[]> get(String base, String token, String... headers) throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create(base.replaceAll("/+$", "") + GROUND))
                .timeout(Duration.ofSeconds(30)).header("Authorization", "Bearer " + token);
        if (headers.length > 0) {
            request.headers(headers);
        }
        return HTTP.send(request.build(), HttpResponse.BodyHandlers.ofByteArray());
    }

    @Test
    void theGroundArrivesWholeAndCompressed() throws Exception {
        String token = Api.signIn("estudiante").accessToken();
        HttpResponse<byte[]> direct = get(Stack.GATEWAY, token);
        HttpResponse<byte[]> through = get(EDGE, token, "Accept-Encoding", "gzip");
        assertEquals(200, direct.statusCode(), "the ground, asked of the gateway");
        assertEquals(200, through.statusCode(), "the ground through the edge");
        assertEquals("gzip", through.headers().firstValue("Content-Encoding").orElse("none"));
        byte[] whole = new GZIPInputStream(new ByteArrayInputStream(through.body())).readAllBytes();
        assertArrayEquals(direct.body(), whole, "what arrives is what the gateway answers, all of it");
        System.out.println("EdgeGroundTest bytes: " + whole.length + " plain, " + through.body().length + " sent");
        assertEquals("private, no-cache", through.headers().firstValue("Cache-Control").orElse("none"), "may be kept, and checked");
    }

    @Test
    void aPhoneThatKeptTheGroundIsNotSentItAgain() throws Exception {
        String token = Api.signIn("estudiante").accessToken();
        HttpResponse<byte[]> first = get(EDGE, token, "Accept-Encoding", "gzip");
        String etag = first.headers().firstValue("ETag").orElse(null);
        assertTrue(etag != null, "the ground through the edge carries an ETag");
        HttpResponse<byte[]> again = get(EDGE, token, "Accept-Encoding", "gzip", "If-None-Match", etag);
        assertEquals(304, again.statusCode(), "asked with the tag it was given");
        assertEquals(0, again.body().length);
        assertEquals("private, no-cache", again.headers().firstValue("Cache-Control").orElse("none"));
    }

    @Test
    void withoutASessionItIsRefusedByTheService() {
        Answer answer = Api.sendTo(EDGE.replaceAll("/+$", ""), "GET", GROUND, null, null, "application/json");
        assertEquals(401, answer.status());
    }

    @Test
    void onlyACampusNameAndOnlyTheGroundAreOpen() {
        String token = Api.signIn("estudiante").accessToken();
        List<String> paths = List.of(
                "/api/map/campuses/Sede%2FPrincipal/ground", "/api/map/campuses/%2e%2e/ground",
                "/api/map/campuses/Sede%2520Principal/ground", "/api/map/campuses/" + "a".repeat(65) + "/ground",
                "/api/map/campuses/" + "a".repeat(2000) + "/ground", "/api/map/campuses/Sede%20%20Principal/ground",
                "/api/map/campuses/%20Sede/ground", "/api/map/campuses/Sede%20/ground", "/api/map/campuses/Sede.Principal/ground",
                "/api/map/campuses/Sede%20Principal/structures", "/api/map/campuses/Sede%20Principal/survey",
                "/api/map/campuses/Sede%20Principal", "/api/map/campuses/Sede%20Principal/ground/", "/api/map/campuses");
        List<String> opened = new ArrayList<>();
        for (int i = 0; i < paths.size(); i++) {
            Answer answer = Api.sendTo(EDGE.replaceAll("/+$", ""), "GET", paths.get(i), token, null, "application/json");
            if (answer.status() != 404 || !answer.raw().contains("No such route")) {
                opened.add((i + 1) + ":" + answer.status());
            }
        }
        assertTrue(opened.isEmpty(), opened.size() + " path(s) were not refused by the edge; positions " + opened);
        Answer put = Api.sendTo(EDGE.replaceAll("/+$", ""), "PUT", GROUND, token, "{}", "application/json");
        assertEquals(405, put.status(), "a write on the ground");
        assertTrue(put.raw().contains("does not take that method"), "refused by the edge, not by the service");
    }
}
