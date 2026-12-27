package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.fail;
import static org.junit.jupiter.api.Assumptions.assumeTrue;
import static java.util.Map.entry;

import co.edu.konradlorenz.kapp.e2e.Api.Session;
import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import java.io.IOException;
import java.net.Socket;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * The ways round the front door: headers that claim to be somebody, each service asked directly without the gateway,
 * and addresses written oddly. A message says how many cases and their numbers, and nothing that was sent or answered.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class PerimeterTest {

    private static final String ANY_ID = "00000000-0000-4000-8000-000000000000";

    private static final Map<String, String> FORGED = Map.ofEntries(
            entry("X-User-Id", ANY_ID), entry("X-User-Email", "administrativo@kforge.dev"),
            entry("X-User-Roles", "ROLE_ADMIN"), entry("X-Forwarded-User", "administrativo"),
            entry("X-Internal-Token", "guessed-internal-token"), entry("X-Original-URL", "/api/map/buildings"),
            entry("X-Rewrite-URL", "/api/map/buildings"), entry("X-HTTP-Method-Override", "GET"),
            entry("Host", "caller.example"), entry("X-Forwarded-Host", "caller.example"),
            entry("X-Forwarded-Prefix", "/api/map"));

    /** How a protected route says no. A `HEAD` with an empty body and a 200 is not one of them. */
    private static final Set<Integer> REFUSED = Set.of(401, 403, 404, 405);

    /** The API's description and its page: served by the gateway for development, never by the public edge. */
    private static final List<String> OPEN_AT_THE_GATEWAY = List.of("/swagger-ui/index.html", "/v3/api-docs",
            "/auth/v3/api-docs", "/users/v3/api-docs", "/semaphore/v3/api-docs", "/schedule/v3/api-docs",
            "/map/v3/api-docs");

    /** The longest prefix that matches an operation's path says which service answers it. */
    private static final Map<String, String> SERVICE_OF = new LinkedHashMap<>();
    static {
        SERVICE_OF.put("/auth/", "auth");
        SERVICE_OF.put("/.well-known/", "auth");
        SERVICE_OF.put("/api/users", "user");
        SERVICE_OF.put("/api/semaphore", "semaphore");
        SERVICE_OF.put("/api/catalog", "semaphore");
        SERVICE_OF.put("/api/schedule", "schedule");
        SERVICE_OF.put("/api/map", "map");
        SERVICE_OF.put("/api/notifications", "notification");
        SERVICE_OF.put("/api/lost-and-found", "lost-and-found");
        SERVICE_OF.put("/api/damage-reports", "report");
    }

    private List<Operation> operations;
    private Session student;

    @BeforeAll
    void setUp() {
        Stack.awaitReady();
        operations = Contracts.all();
        student = Api.signIn("estudiante");
    }

    @Test
    void headersThatClaimToBeSomebodyChangeNothing() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (int i = 0; i < operations.size(); i++) {
            Operation op = operations.get(i);
            if (op.open() || !op.method().equals("GET") || op.path().contains("{")) {
                continue;
            }
            cases++;
            int anonymous = status(Stack.GATEWAY, "GET", op.path(), null, FORGED);
            if (anonymous != 401) {
                problems.add("h" + i + "a:" + anonymous);
            }
            int plain = status(Stack.GATEWAY, "GET", op.path(), student.accessToken(), Map.of());
            int forged = status(Stack.GATEWAY, "GET", op.path(), student.accessToken(), FORGED);
            if (plain != forged) {
                problems.add("h" + i + "b:" + plain + ">" + forged);
            }
        }
        System.out.println("PerimeterTest headers: " + cases + " reads asked with forged identity headers");
        report("forged headers", problems);
    }

    @Test
    void eachServiceAskedDirectlyStillAsksWhoIsCalling() {
        String direct = System.getenv("KAPP_E2E_DIRECT");
        if (direct == null && "true".equals(System.getenv("CI"))) {
            fail("CI must say where each service listens (KAPP_E2E_DIRECT)");
        }
        assumeTrue(direct != null, "the services are only reachable on a Linux host");
        Map<String, String> at = new LinkedHashMap<>();
        for (String entry : direct.split(",")) {
            at.put(entry.substring(0, entry.indexOf('=')), entry.substring(entry.indexOf('=') + 1));
        }
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (int i = 0; i < operations.size(); i++) {
            Operation op = operations.get(i);
            if (op.open() || op.path().startsWith("/internal/")) {
                continue;
            }
            String base = at.get(serviceOf(op.path()));
            String path = op.path().replaceAll("\\{[^}]+}", ANY_ID);
            cases++;
            // A development-only route is closed here, as on a server: 404 to everybody, before any token is read.
            int anonymous = status(base, op.method(), path, null, FORGED);
            if (anonymous != (op.developmentOnly() ? 404 : 401)) {
                problems.add("d" + i + "a:" + anonymous);
            }
            // An upload asked with a JSON body is refused for its type before its role; AccessRulesTest asks it properly.
            if (!op.multipart() && !op.roles().isEmpty() && op.roles().stream().noneMatch(student::has)) {
                int outsider = status(base, op.method(), path, student.accessToken(), Map.of());
                if (outsider != (op.developmentOnly() ? 404 : 403)) {
                    problems.add("d" + i + "b:" + outsider);
                }
            }
        }
        // Service-to-service routes: without the shared secret, or with a wrong one, nothing.
        String[][] internal = {{"user", "POST", "/internal/users"}, {"user", "PUT", "/internal/users/" + ANY_ID + "/roles"},
                {"user", "DELETE", "/internal/users/" + ANY_ID}, {"auth", "POST", "/internal/credentials/" + ANY_ID + "/status"},
                {"notification", "POST", "/internal/notifications"}};
        for (int i = 0; i < internal.length; i++) {
            for (Map<String, String> headers : List.of(Map.<String, String>of(), Map.of("X-Internal-Token", "guessed-internal-token"))) {
                cases++;
                if (status(at.get(internal[i][0]), internal[i][1], internal[i][2], student.accessToken(), headers) != 401) {
                    problems.add("i" + i);
                }
                if (status(Stack.GATEWAY, internal[i][1], internal[i][2], student.accessToken(), headers) != 404) {
                    problems.add("g" + i);
                }
            }
        }
        int s = 0;
        for (String base : at.values()) {
            for (String path : List.of("/actuator/env", "/actuator/heapdump", "/actuator/configprops")) {
                cases++;
                if (status(base, "GET", path, null, Map.of()) / 100 == 2) {
                    problems.add("a" + s);
                }
            }
            s++;
        }
        System.out.println("PerimeterTest direct: " + cases + " requests sent straight to " + at.size() + " services");
        report("service asked directly", problems);
    }

    @Test
    void anAddressWrittenOddlyOpensNothing() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        int emptyPreflights = 0;
        List<String> administrators = List.of("/api/users", "/auth/admin/visitor-passes", "/api/lost-and-found/reception/items");
        List<String> protectedReads = List.of("/api/users/me", "/api/schedule/me", "/api/map/buildings", "/api/notifications/me");
        List<String> doors = doors();
        for (int b = 0; b < doors.size(); b++) {
            for (int i = 0; i < administrators.size() + protectedReads.size(); i++) {
                boolean admin = i < administrators.size();
                String path = admin ? administrators.get(i) : protectedReads.get(i - administrators.size());
                String token = admin ? student.accessToken() : null;
                List<String> variants = variants(path);
                for (int v = 0; v < variants.size(); v++) {
                    cases++;
                    Answer answer = send(doors.get(b), "GET", variants.get(v), token, Map.of());
                    // 400: the address could not be read, which is a refusal too.
                    if (answer.status() != 400 && !REFUSED.contains(answer.status())) {
                        problems.add("p" + b + "-" + i + "-" + v + ":" + answer.status());
                    }
                }
                List<String> methods = List.of("HEAD", "OPTIONS", "TRACE", "PROPFIND", "PATCH", "FOO");
                for (int m = 0; m < methods.size(); m++) {
                    cases++;
                    Answer answer = send(doors.get(b), methods.get(m), path, token, Map.of());
                    if (methods.get(m).equals("OPTIONS") && answer.status() / 100 == 2 && answer.empty()) {
                        emptyPreflights++;
                    } else if (!REFUSED.contains(answer.status()) && answer.status() != 400) {
                        problems.add("m" + b + "-" + i + "-" + m + ":" + answer.status());
                    }
                }
            }
            List<String> never = List.of("/actuator/env", "/actuator/gateway/routes", "/api/users/actuator/env");
            for (int n = 0; n < never.size(); n++) {
                cases++;
                Answer answer = send(doors.get(b), "GET", never.get(n), null, Map.of());
                if (answer.status() / 100 == 2 && !answer.empty()) {
                    problems.add("n" + b + "-" + n + ":" + answer.status());
                }
            }
        }
        System.out.println("PerimeterTest paths: " + cases + " odd addresses and methods at " + doors.size()
                + " doors, each written to the socket as it stands; " + emptyPreflights + " empty OPTIONS answers");
        report("odd address", problems);
    }

    @Test
    void theApiDescriptionIsOpenAtTheGatewayAndClosedAtTheEdge() {
        List<String> problems = new ArrayList<>();
        List<String> doors = doors();
        for (int b = 0; b < doors.size(); b++) {
            for (int n = 0; n < OPEN_AT_THE_GATEWAY.size(); n++) {
                int status = send(doors.get(b), "GET", OPEN_AT_THE_GATEWAY.get(n), null, Map.of()).status();
                if (b == 0 ? status != 200 : status != 404) {
                    problems.add("o" + b + "-" + n + ":" + status);
                }
            }
        }
        System.out.println("PerimeterTest description: " + OPEN_AT_THE_GATEWAY.size() + " addresses at "
                + doors.size() + " doors");
        report("API description", problems);
    }

    /** The gateway first, then the public edge where the run has one. */
    private static List<String> doors() {
        String edge = System.getenv("KAPP_E2E_EDGE");
        if (edge == null && "true".equals(System.getenv("CI"))) {
            fail("CI must say where the edge listens (KAPP_E2E_EDGE)");
        }
        return edge == null ? List.of(Stack.GATEWAY) : List.of(Stack.GATEWAY, edge);
    }

    private static List<String> variants(String path) {
        String rest = path.substring(1);
        String head = rest.substring(0, rest.indexOf('/'));
        String tail = rest.substring(head.length());
        return List.of(
                "//" + rest, "/" + head + "/" + tail, path + "/", path + "//", path.toUpperCase(), path + ";x=1",
                path + ".json", "/" + head + "/.." + path, "/" + head + "/%2e%2e" + path, "/" + head + "/..;" + path,
                "/api/map/.." + path, "/" + head + "%2f" + tail.substring(1), "/%2e/" + rest, path + "%20", path + "%00",
                "/auth/health/.." + "/.." + path);
    }

    private static String serviceOf(String path) {
        return SERVICE_OF.entrySet().stream().filter(e -> path.startsWith(e.getKey())).map(Map.Entry::getValue)
                .findFirst().orElseThrow(() -> new AssertionError("no service known for an operation"));
    }

    private static int status(String base, String method, String path, String token, Map<String, String> headers) {
        return send(base, method, path, token, headers).status();
    }

    /** `status` is -1 when the connection closed without an answer. */
    private record Answer(int status, boolean empty) {}

    /**
     * Writes the request to the socket byte for byte: an HTTP client normalises or refuses some of the addresses
     * an attacker would send, and does not let {@code Host} be chosen.
     */
    private static Answer send(String base, String method, String path, String token, Map<String, String> headers) {
        URI door = URI.create(base);
        boolean body = method.equals("POST") || method.equals("PUT") || method.equals("PATCH");
        StringBuilder request = new StringBuilder(method).append(' ').append(path).append(" HTTP/1.1\r\n");
        if (!headers.containsKey("Host")) {
            request.append("Host: ").append(door.getAuthority()).append("\r\n");
        }
        headers.forEach((name, value) -> request.append(name).append(": ").append(value).append("\r\n"));
        if (token != null) {
            request.append("Authorization: Bearer ").append(token).append("\r\n");
        }
        if (body) {
            request.append("Content-Type: application/json\r\nContent-Length: 2\r\n");
        }
        request.append("Connection: close\r\n\r\n").append(body ? "{}" : "");
        try (Socket socket = new Socket(door.getHost(), door.getPort())) {
            socket.setSoTimeout(20_000);
            socket.getOutputStream().write(request.toString().getBytes(StandardCharsets.ISO_8859_1));
            String answer = new String(socket.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
            if (!answer.startsWith("HTTP/")) {
                return new Answer(-1, true);
            }
            int end = answer.indexOf("\r\n\r\n");
            String rest = end < 0 ? "" : answer.substring(end + 4).strip();
            return new Answer(Integer.parseInt(answer.substring(9, 12)), rest.isEmpty() || rest.equals("0"));
        } catch (IOException e) {
            throw new AssertionError("a request failed (" + e.getClass().getSimpleName() + ")");
        }
    }

    private static void report(String caseType, List<String> problems) {
        if (!problems.isEmpty()) {
            fail(problems.size() + " case(s) of '" + caseType + "' were not refused; " + problems);
        }
    }
}
