package co.edu.konradlorenz.kapp.e2e;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;

/**
 * A client of the gateway, which is the only address a real client has. It never logs: a failure message holds
 * the method, the path's first words and the status, and never a body or a header.
 */
final class Api {

    /** What an answer was, with its body read once and not printed anywhere. */
    record Answer(int status, JsonNode body, String raw) {
        JsonNode json() {
            return body;
        }
    }

    /** What signing in gave: the tokens and who they are for. Its `toString` shows none of it. */
    record Session(String accessToken, String refreshToken, String userId, JsonNode roles) {
        @Override
        public String toString() {
            return "Session[...]";
        }

        boolean has(String role) {
            for (JsonNode r : roles) {
                if (role.equals(r.asText())) {
                    return true;
                }
            }
            return false;
        }
    }

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();

    private Api() {}

    /** Signs in as the person who types `userName` at the test server, through `POST /auth/microsoft`. */
    static Session signIn(String userName) {
        Stack.awaitReady();
        String idToken = Oidc.idToken(userName);
        Answer answer = send("POST", "/auth/microsoft", null, "{\"idToken\":\"" + idToken + "\",\"client\":\"APP\"}");
        expect(answer, 200, "signing in as the test user '" + userName + "'");
        return session(answer);
    }

    /** `POST /auth/refresh`: the new tokens when it is 200, the answer otherwise. */
    static Answer refresh(String refreshToken) {
        return send("POST", "/auth/refresh", null, "{\"refreshToken\":\"" + refreshToken + "\"}");
    }

    static Session session(Answer answer) {
        JsonNode b = answer.json();
        return new Session(b.path("accessToken").asText(), b.path("refreshToken").asText(), b.path("userId").asText(), b.path("roles"));
    }

    static Answer get(String path, String accessToken) {
        return send("GET", path, accessToken, null);
    }

    static Answer post(String path, String accessToken, String body) {
        return send("POST", path, accessToken, body);
    }

    static Answer put(String path, String accessToken, String body) {
        return send("PUT", path, accessToken, body);
    }

    static Answer delete(String path, String accessToken) {
        return send("DELETE", path, accessToken, null);
    }

    /** `403` and `404` and the like are answers a journey asserts on, so this one does not throw on them. */
    static Answer send(String method, String path, String accessToken, String body) {
        return send(method, path, accessToken, body, "application/json");
    }

    /** The same, with the body's media type given: a route that takes an upload does not answer a JSON body. */
    /** How many times a call waited out the gateway's limit: shown at the end of a run, to see where the time went. */
    static final java.util.concurrent.atomic.AtomicInteger WAITS = new java.util.concurrent.atomic.AtomicInteger();

    static Answer send(String method, String path, String accessToken, String body, String contentType) {
        return sendTo(Stack.GATEWAY, method, path, accessToken, body, contentType);
    }

    /** The same, to another address than the gateway's: the public edge, in front of it. */
    static Answer sendTo(String base, String method, String path, String accessToken, String body, String contentType) {
        try {
            for (int attempt = 0; ; attempt++) {
                HttpRequest.Builder request = HttpRequest.newBuilder(URI.create(base + path)).timeout(Duration.ofSeconds(30));
                if (accessToken != null) {
                    request.header("Authorization", "Bearer " + accessToken);
                }
                if (body != null) {
                    request.header("Content-Type", contentType);
                }
                request.method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
                HttpResponse<String> response = HTTP.send(request.build(), HttpResponse.BodyHandlers.ofString());
                // The gateway limits the credential endpoints per minute; a journey that signs in several times waits it out.
                if (response.statusCode() == 429 && attempt < 3) {
                    WAITS.incrementAndGet();
                    long wait = response.headers().firstValueAsLong("Retry-After").orElse(20);
                    Thread.sleep(Math.min(wait, 65) * 1000);
                    continue;
                }
                String raw = response.body() == null ? "" : response.body();
                JsonNode parsed = raw.isBlank() ? JSON.nullNode() : parse(raw);
                return new Answer(response.statusCode(), parsed, raw);
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new AssertionError("Interrupted during " + method + " " + shown(path));
        } catch (Exception e) {
            throw new AssertionError(method + " " + shown(path) + " failed (" + e.getClass().getSimpleName() + ")");
        }
    }

    static void expect(Answer answer, int status, String doing) {
        if (answer.status() != status) {
            throw new AssertionError("Expected " + status + " while " + doing + ", got " + answer.status());
        }
    }

    private static JsonNode parse(String raw) {
        try {
            return JSON.readTree(raw);
        } catch (Exception e) {
            return JSON.nullNode();
        }
    }

    /** A path without its query: a query can hold a name or a room. */
    static String shown(String path) {
        int q = path.indexOf('?');
        return q < 0 ? path : path.substring(0, q) + "?...";
    }
}
