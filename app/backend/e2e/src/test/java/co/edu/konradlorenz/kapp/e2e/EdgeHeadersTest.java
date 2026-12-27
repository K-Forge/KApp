package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.Socket;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/**
 * What reaches the service behind the edge. CI starts a second edge, made by the same generator, in front of a
 * throwaway server that answers with the headers it was sent ({@code KAPP_E2E_EDGE_ECHO} is that edge's address).
 */
class EdgeHeadersTest {

    private static final String ECHO = System.getenv("KAPP_E2E_EDGE_ECHO");
    private static final Set<String> MAY_ARRIVE = Set.of("host", "authorization", "content-type", "content-length", "accept",
            "if-none-match", "x-forwarded-for");

    @BeforeAll
    static void thereIsAnEdgeInFrontOfTheEcho() {
        assumeTrue(ECHO != null && !ECHO.isBlank(), "no edge in front of the echo: KAPP_E2E_EDGE_ECHO is not set");
    }

    private static JsonNode send(String requestLine, List<String> headers, String body) throws IOException {
        URI edge = URI.create(ECHO);
        try (Socket socket = new Socket(edge.getHost(), edge.getPort())) {
            socket.setSoTimeout(10_000);
            StringBuilder request = new StringBuilder(requestLine).append("\r\n");
            if (headers.stream().noneMatch(header -> header.toLowerCase().startsWith("host:"))) {
                request.append("Host: ").append(edge.getHost()).append("\r\n");
            }
            headers.forEach(header -> request.append(header).append("\r\n"));
            if (body != null) {
                request.append("Content-Length: ").append(body.getBytes(StandardCharsets.UTF_8).length).append("\r\n");
            }
            request.append("Connection: close\r\n\r\n");
            if (body != null) {
                request.append(body);
            }
            socket.getOutputStream().write(request.toString().getBytes(StandardCharsets.UTF_8));
            socket.getOutputStream().flush();
            String response = new String(socket.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
            return new ObjectMapper().readTree(response.substring(response.indexOf("\r\n\r\n") + 4));
        }
    }

    @Test
    void onlyTheHeadersTheAppsUseReachTheService() throws IOException {
        JsonNode got = send("GET /api/users/me HTTP/1.1", List.of(
                "Host: caller-wrote-this.example", "Authorization: Bearer a-token", "Accept: application/json",
                "If-None-Match: \"v1\"", "X-Internal-Token: a-secret", "X-User-Email: someone@example.invalid",
                "X-Forwarded-For: 6.6.6.6", "X-Forwarded-Host: caller-wrote-this.example", "X-Forwarded-Proto: https",
                "X-Real-IP: 6.6.6.6", "Forwarded: for=6.6.6.6", "X-Invented-Tomorrow: 1", "Cookie: a=b",
                "User-Agent: a-phone", "Accept-Encoding: gzip"), null).path("headers");
        List<String> extra = new ArrayList<>();
        got.fieldNames().forEachRemaining(name -> {
            if (!MAY_ARRIVE.contains(name)) {
                extra.add(name);
            }
        });
        assertTrue(extra.isEmpty(), extra.size() + " header(s) reached the service that the edge should have dropped");
        assertEquals("Bearer a-token", got.path("authorization").asText());
        assertEquals("application/json", got.path("accept").asText());
        assertEquals("\"v1\"", got.path("if-none-match").asText());
    }

    @Test
    void theServiceIsToldTheAddressTheProxyWroteAndItsOwnHost() throws IOException {
        JsonNode got = send("GET /api/users/me HTTP/1.1", List.of("Host: caller-wrote-this.example",
                "X-Forwarded-For: 6.6.6.6, 7.7.7.7"), null).path("headers");
        // From the loopback, where only Funnel is, the header is believed, and only its last address.
        assertEquals("7.7.7.7", got.path("x-forwarded-for").asText(), "the last address, not the ones before it");
        assertTrue(!got.path("host").asText().contains("caller-wrote-this"), "the host the caller wrote");
    }

    @Test
    void withNoAddressNamedTheServiceIsToldTheLoopback() throws IOException {
        JsonNode got = send("GET /api/users/me HTTP/1.1", List.of(), null).path("headers");
        assertEquals("127.0.0.1", got.path("x-forwarded-for").asText());
    }

    @Test
    void aBodyArrivesWithItsLength() throws IOException {
        String body = "{\"refreshToken\":\"x\"}";
        JsonNode got = send("POST /auth/refresh HTTP/1.1", List.of("Content-Type: application/json"), body);
        assertEquals(body.length(), got.path("bodyLength").asInt());
        assertEquals(String.valueOf(body.length()), got.path("headers").path("content-length").asText());
        assertEquals("application/json", got.path("headers").path("content-type").asText());
    }
}
