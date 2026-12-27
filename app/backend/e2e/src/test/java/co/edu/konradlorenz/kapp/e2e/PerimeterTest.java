package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.fail;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Session;
import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * The ways round the front door: headers that claim to be somebody, each service asked directly without the gateway,
 * and addresses written oddly. A message says how many cases and their numbers, and nothing that was sent or answered.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class PerimeterTest {

    private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();
    private static final String ANY_ID = "00000000-0000-4000-8000-000000000000";

    private static final Map<String, String> FORGED = Map.of(
            "X-User-Id", ANY_ID, "X-User-Email", "administrativo@kforge.dev", "X-User-Roles", "ROLE_ADMIN",
            "X-Forwarded-User", "administrativo", "X-Internal-Token", "guessed-internal-token",
            "X-Original-URL", "/api/map/buildings", "X-HTTP-Method-Override", "GET");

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
            if (status(Stack.GATEWAY, "GET", op.path(), null, FORGED) != 401) {
                problems.add("h" + i + "a");
            }
            if (status(Stack.GATEWAY, "GET", op.path(), student.accessToken(), FORGED)
                    != status(Stack.GATEWAY, "GET", op.path(), student.accessToken(), Map.of())) {
                problems.add("h" + i + "b");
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
            // The password routes are closed (404) before anything is read; open operations ask for nothing.
            if (op.open() || op.path().startsWith("/auth/login") || op.path().startsWith("/auth/register")
                    || op.path().startsWith("/auth/password") || op.path().startsWith("/auth/verify")) {
                continue;
            }
            String base = at.get(serviceOf(op.path()));
            String path = op.path().replaceAll("\\{[^}]+}", ANY_ID);
            cases++;
            if (status(base, op.method(), path, null, FORGED) != 401) {
                problems.add("d" + i + "a");
            }
            // An upload asked with a JSON body is refused for its type before its role; AccessRulesTest asks it properly.
            if (!op.multipart() && !op.roles().isEmpty() && op.roles().stream().noneMatch(student::has)
                    && status(base, op.method(), path, student.accessToken(), Map.of()) != 403) {
                problems.add("d" + i + "b");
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
        List<String> bases = new ArrayList<>(List.of(Stack.GATEWAY));
        String edge = System.getenv("KAPP_E2E_EDGE");
        if (edge != null) {
            bases.add(edge);
        }
        List<String> problems = new ArrayList<>();
        int cases = 0;
        List<String> administrators = List.of("/api/users", "/auth/admin/visitor-passes", "/api/lost-and-found/reception/items");
        List<String> protectedReads = List.of("/api/users/me", "/api/schedule/me", "/api/map/buildings", "/api/notifications/me");
        for (int b = 0; b < bases.size(); b++) {
            for (int i = 0; i < administrators.size() + protectedReads.size(); i++) {
                boolean admin = i < administrators.size();
                String path = admin ? administrators.get(i) : protectedReads.get(i - administrators.size());
                String token = admin ? student.accessToken() : null;
                List<String> variants = variants(path);
                for (int v = 0; v < variants.size(); v++) {
                    cases++;
                    if (answersWithData(bases.get(b), "GET", variants.get(v), token)) {
                        problems.add("p" + b + "-" + i + "-" + v);
                    }
                }
                List<String> methods = List.of("HEAD", "OPTIONS", "TRACE", "PROPFIND", "PATCH", "FOO");
                for (int m = 0; m < methods.size(); m++) {
                    cases++;
                    if (answersWithData(bases.get(b), methods.get(m), path, token)) {
                        problems.add("m" + b + "-" + i + "-" + m);
                    }
                }
            }
            List<String> never = List.of("/actuator/env", "/actuator/gateway/routes", "/swagger-ui/index.html", "/swagger-ui.html",
                    "/v3/api-docs", "/auth/v3/api-docs", "/users/v3/api-docs", "/map/v3/api-docs", "/api/users/actuator/env");
            for (int n = 0; n < never.size(); n++) {
                cases++;
                if (answersWithData(bases.get(b), "GET", never.get(n), null)) {
                    problems.add("n" + b + "-" + n);
                }
            }
        }
        System.out.println("PerimeterTest paths: " + cases + " odd addresses and methods at " + bases.size() + " doors");
        report("odd address", problems);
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

    /** A 2xx that carries something: a preflight or a `HEAD` with an empty body gives nothing away. */
    private static boolean answersWithData(String base, String method, String path, String token) {
        HttpResponse<String> response = send(base, method, path, token, Map.of());
        return response != null && response.statusCode() / 100 == 2 && response.body() != null && !response.body().isBlank();
    }

    private static String serviceOf(String path) {
        return SERVICE_OF.entrySet().stream().filter(e -> path.startsWith(e.getKey())).map(Map.Entry::getValue)
                .findFirst().orElseThrow(() -> new AssertionError("no service known for an operation"));
    }

    private static int status(String base, String method, String path, String token, Map<String, String> headers) {
        HttpResponse<String> response = send(base, method, path, token, headers);
        return response == null ? -1 : response.statusCode();
    }

    /** `null` when the client itself cannot write the address, which reaches nothing. */
    private static HttpResponse<String> send(String base, String method, String path, String token, Map<String, String> headers) {
        try {
            boolean body = method.equals("POST") || method.equals("PUT") || method.equals("PATCH");
            HttpRequest.Builder request = HttpRequest.newBuilder(URI.create(base + path)).timeout(Duration.ofSeconds(20))
                    .method(method, body ? HttpRequest.BodyPublishers.ofString("{}") : HttpRequest.BodyPublishers.noBody());
            if (body) {
                request.header("Content-Type", "application/json");
            }
            if (token != null) {
                request.header("Authorization", "Bearer " + token);
            }
            headers.forEach(request::header);
            return HTTP.send(request.build(), HttpResponse.BodyHandlers.ofString());
        } catch (IllegalArgumentException e) {
            return null;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new AssertionError("interrupted");
        } catch (Exception e) {
            throw new AssertionError("a request failed (" + e.getClass().getSimpleName() + ")");
        }
    }

    private static void report(String caseType, List<String> problems) {
        if (!problems.isEmpty()) {
            fail(problems.size() + " case(s) of '" + caseType + "' were not refused; " + problems);
        }
    }
}
