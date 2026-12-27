package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.TestInfo;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * Every operation of the contracts, through the gateway, against the rule written for it in
 * `access-rules.json`: with no token, with each kind of bad token, and with a real person whose role the
 * contract does not list. The list of operations is the contracts', so an operation added without a rule fails
 * here, and so does a rule that no longer matches the contract's `x-roles`.
 *
 * A message names the operation and the case, and the status; never a token, a body or a header.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class AccessRulesTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final String ANY_ID = "00000000-0000-4000-8000-000000000000";

    private List<Operation> operations;
    private Map<String, JsonNode> rules;
    private People people;

    private long startedAt;

    @BeforeEach
    void start() {
        startedAt = System.nanoTime();
    }

    /** Seconds and waits only: the log says where the time went, and nothing about what was sent or answered. */
    @AfterEach
    void timing(TestInfo info) {
        System.out.println("AccessRulesTest " + info.getTestMethod().map(m -> m.getName()).orElse("?") + ": "
                + (System.nanoTime() - startedAt) / 1_000_000_000 + " s, " + Api.WAITS.get() + " waits so far");
    }

    @BeforeAll
    void setUp() throws Exception {
        Stack.awaitReady();
        operations = Contracts.all();
        rules = new LinkedHashMap<>();
        try (InputStream in = getClass().getResourceAsStream("/access-rules.json")) {
            for (JsonNode rule : JSON.readTree(in).path("operations")) {
                rules.put(rule.path("op").asText(), rule);
            }
        }
        people = People.make();
    }

    @Test
    @Order(1)
    void everyOperationOfTheContractsHasItsRuleAndNoRuleIsLeftOver() {
        Set<String> inContracts = new HashSet<>();
        List<String> problems = new ArrayList<>();
        for (Operation operation : operations) {
            inContracts.add(operation.key());
            JsonNode rule = rules.get(operation.key());
            if (rule == null) {
                problems.add("no rule for " + operation.key());
                continue;
            }
            String kind = rule.path("kind").asText();
            if (operation.open() != "OPEN".equals(kind) && !"DEVELOPMENT_ONLY".equals(kind)) {
                problems.add(operation.key() + ": the contract says " + (operation.open() ? "open" : "not open") + " and the rule says " + kind);
            }
            List<String> ruleRoles = new ArrayList<>();
            rule.path("roles").forEach(r -> ruleRoles.add(r.asText()));
            if (!ruleRoles.equals(operation.roles())) {
                problems.add(operation.key() + ": the rule's roles are not the contract's x-roles");
            }
            if ("OPEN".equals(kind) && rule.path("limit").asText("").isBlank()) {
                problems.add(operation.key() + ": an open operation needs its limit written down");
            }
        }
        for (String key : rules.keySet()) {
            if (!inContracts.contains(key)) {
                problems.add("a rule for " + key + ", which no contract has");
            }
        }
        assertTrue(problems.isEmpty(), String.join("; ", problems));
    }

    @Test
    @Order(2)
    void everyRoleHasAPersonWhoHoldsIt() {
        for (String role : List.of("ADMIN", "STUDENT", "PROFESSOR", "STAFF", "UNASSIGNED", "RECEPTION", "MAINTENANCE", "GUEST")) {
            Session person = people.byRole.get(role);
            assertTrue(person != null && person.has("ROLE_" + role), "The person made for " + role + " does not hold ROLE_" + role);
        }
    }

    @Test
    @Order(3)
    void withNoTokenEveryOperationAnswersWhatItsRuleSays() {
        List<String> problems = new ArrayList<>();
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (rule == null || "OPEN".equals(rule.path("kind").asText())) {
                continue;
            }
            int got = call(operation, null).status();
            if (got != rule.path("withoutToken").asInt()) {
                problems.add(code(operation));
            }
        }
        report("no token", problems);
    }

    @Test
    @Order(4)
    void everyKindOfBadTokenIsRefusedEverywhere() {
        Session student = people.byRole.get("STUDENT");
        String microsoft = Oidc.idToken("estudiante");
        Map<String, String> bad = Tokens.bad(student.accessToken(), microsoft, student.refreshToken());
        List<String> problems = new ArrayList<>();
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (rule == null || "OPEN".equals(rule.path("kind").asText())) {
                continue;
            }
            // A route that is only there in development answers 404 to everyone, before any token is read, and the
            // gateway limits the password routes per minute: one bad token proves it, and the rest would only wait.
            boolean oneIsEnough = "DEVELOPMENT_ONLY".equals(rule.path("kind").asText());
            for (Map.Entry<String, String> token : bad.entrySet()) {
                int got = call(operation, token.getValue()).status();
                if (got != rule.path("badToken").asInt()) {
                    problems.add(code(operation));
                }
                if (oneIsEnough) {
                    break;
                }
            }
        }
        report("bad token", problems);
    }

    @Test
    @Order(5)
    void everyPersonWhoDoesNotHoldTheRoleIsRefused() {
        List<String> problems = new ArrayList<>();
        int asked = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (rule == null || "OPEN".equals(rule.path("kind").asText())) {
                continue;
            }
            JsonNode expected = rule.path("wrongRole");
            List<Map.Entry<String, Session>> outsiders = outsidersOf(operation);
            if (outsiders.isEmpty()) {
                if (!expected.isNull() || rule.path("why").asText("").isBlank()) {
                    problems.add(code(operation));
                }
                continue;
            }
            if (expected.isNull()) {
                problems.add(code(operation));
                continue;
            }
            // A route that only exists in development answers 404 to everybody before any role is read, and the
            // gateway limits the password routes per minute: one person proves it.
            boolean oneIsEnough = "DEVELOPMENT_ONLY".equals(rule.path("kind").asText());
            for (Map.Entry<String, Session> outsider : outsiders) {
                asked++;
                if (call(operation, outsider.getValue().accessToken()).status() != expected.asInt()) {
                    problems.add(code(operation));
                    break;
                }
                if (oneIsEnough) {
                    break;
                }
            }
        }
        System.out.println("AccessRulesTest outsiders asked: " + asked);
        report("wrong role", problems);
    }

    /** The other half: a rule that is too tight passes every test that only looks for refusals. */
    @Test
    @Order(6)
    void everyPersonWhoHoldsTheRoleIsLetIn() {
        List<String> problems = new ArrayList<>();
        int asked = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            String kind = rule == null ? "" : rule.path("kind").asText();
            if (!"ROLES".equals(kind)) {
                continue;
            }
            for (Map.Entry<String, Session> person : people.byRole.entrySet()) {
                boolean holds = false;
                for (String role : operation.roles()) {
                    holds |= person.getValue().has(role);
                }
                if (!holds) {
                    continue;
                }
                asked++;
                int got = call(operation, person.getValue().accessToken()).status();
                // Whatever the service says about an id that does not exist or a body that is empty, it is not a
                // refusal of the person, and it is not a crash.
                if (got == 401 || got == 403 || got >= 500) {
                    problems.add(code(operation));
                    break;
                }
            }
        }
        System.out.println("AccessRulesTest role holders asked: " + asked);
        report("role holder", problems);
    }

    @Test
    @Order(7)
    void theOperationsOpenWithoutASessionAreTheWrittenList() {
        List<String> open = new ArrayList<>();
        for (Operation operation : operations) {
            if (operation.open() && !"DEVELOPMENT_ONLY".equals(rules.get(operation.key()).path("kind").asText())) {
                open.add(operation.key());
            }
        }
        assertEquals(List.of(
                "GET /.well-known/jwks.json",
                "GET /auth/health",
                "GET /auth/sign-in-options",
                "POST /auth/logout",
                "POST /auth/microsoft",
                "POST /auth/refresh",
                "POST /auth/visitor-passes/{code}/redeem"), open, "The operations open without a session are not the ones written down");
    }

    /** Short, stable name of an operation: its place in `access-rules.json`, which is what a report says instead of the operation. */
    private String code(Operation operation) {
        int index = 0;
        for (String key : rules.keySet()) {
            if (key.equals(operation.key())) {
                return "r" + String.format("%03d", index);
            }
            index++;
        }
        return "r???";
    }

    /**
     * These messages go to a log anybody can read, so a failure says how many cases and which operations, by code, and
     * nothing about which token was believed or what came back. The codes are read against `access-rules.json`.
     */
    private static void report(String caseType, List<String> problems) {
        if (!problems.isEmpty()) {
            List<String> codes = new ArrayList<>(new java.util.TreeSet<>(problems));
            fail(problems.size() + " case(s) of '" + caseType + "' did not answer what their rule says; operations " + codes);
        }
    }

    /** The first person made whose roles share none with the operation's. */
    /** Everybody who holds none of the roles the contract lists for the operation. */
    private List<Map.Entry<String, Session>> outsidersOf(Operation operation) {
        List<Map.Entry<String, Session>> outsiders = new ArrayList<>();
        for (Map.Entry<String, Session> person : people.byRole.entrySet()) {
            boolean shares = false;
            for (String role : operation.roles()) {
                shares |= person.getValue().has(role);
            }
            if (!shares) {
                outsiders.add(person);
            }
        }
        return outsiders;
    }

    private static Answer call(Operation operation, String token) {
        String path = operation.path().replaceAll("\\{[^}]+}", ANY_ID);
        boolean hasBody = !operation.method().equals("GET") && !operation.method().equals("DELETE");
        if (hasBody && operation.multipart()) {
            // An upload with nothing in it: what matters here is who is let in, not what they send.
            return Api.send(operation.method(), path, token, "--x--\r\n", "multipart/form-data; boundary=x");
        }
        return Api.send(operation.method(), path, token, hasBody ? "{}" : null);
    }
}
