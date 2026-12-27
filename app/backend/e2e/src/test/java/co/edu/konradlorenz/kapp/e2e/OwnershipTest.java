package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.InputStream;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.function.Function;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * A valid session asking for another person's data. Two students of the same role, A and B: B reads, changes and
 * deletes what A really made, by its real id, and A's data must stay as it was; B sends A's identity in the
 * query and the body of the operations that read the caller from the token, and it must be ignored or refused.
 *
 * Every rule of `access-rules.json` says whose data it touches (`data`); an operation without it fails here, and so
 * does an owned one this test has no way to make a resource for. A message says how many cases and which
 * operations, by code (`rNNN`), and never an id, a body or a token.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class OwnershipTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final List<String> KINDS = List.of("OWN", "OWNED", "STAFF", "SHARED");
    /** Names a response of a role that sees other people's data has no reason to carry. */
    private static final List<String> NEVER_SHOWN = List.of("password", "passwordHash", "refreshToken", "accessToken", "token",
            "tokenHash", "secret", "deliveryCode", "handInCode", "documentNumber", "idToken");

    private List<Operation> operations;
    private Map<String, JsonNode> rules;
    private List<String> codes;
    private Session a;
    private Session b;
    private People people;
    private int skipped;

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
        codes = new ArrayList<>(rules.keySet());
        people = People.make();
        a = people.byRole.get("STUDENT");
        b = Api.signIn("estudiante2");
    }

    @Test
    @Order(1)
    void everyOperationSaysWhoseDataItTouchesAndEveryOwnedOneCanBeTried() {
        List<String> problems = new ArrayList<>();
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (rule == null || !"ROLES".equals(rule.path("kind").asText())) {
                continue;
            }
            String data = rule.path("data").asText("");
            if (!KINDS.contains(data)) {
                problems.add(code(operation));
            } else if ("OWNED".equals(data) && !scenarios().containsKey(operation.key())) {
                problems.add(code(operation));
            }
        }
        report("classification", problems);
    }

    @Test
    @Order(2)
    void anotherPersonOfTheSameRoleCannotReadChangeOrDeleteWhatBelongsToSomeoneElse() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        Map<String, Resource> made = new LinkedHashMap<>();
        for (Operation operation : operations) {
            if (!"OWNED".equals(rules.get(operation.key()).path("data").asText())) {
                continue;
            }
            Scenario scenario = scenarios().get(operation.key());
            Resource resource = made.computeIfAbsent(scenario.name, n -> scenario.make.apply(this));
            if (resource == null) {
                skipped++;
                continue;
            }
            Answer got = Api.send(operation.method(), resource.pathOf(operation), b.accessToken(), bodyFor(operation));
            cases++;
            if (got.status() != 404) {
                problems.add(code(operation));
            }
        }
        for (Resource resource : made.values()) {
            if (resource != null && !resource.stillAsItWas(this)) {
                problems.add("changed " + resource.name);
            }
            // A device is not read back anywhere: A removing it is the proof it was still there.
            if (resource != null && resource.name.equals("device")
                    && Api.delete("/api/notifications/me/devices/" + resource.id, a.accessToken()).status() / 100 != 2) {
                problems.add("changed device");
            }
        }
        System.out.println("OwnershipTest owned: " + cases + " cases asked, " + skipped + " operations without a resource to try");
        report("owned by someone else", problems);
    }

    @Test
    @Order(3)
    void whatTheTokenSaysIsNotChangedByWhoElseTheRequestNames() {
        String other = a.userId();
        String email = Api.get("/api/users/me", a.accessToken()).json().path("email").asText("a@example.org");
        String query = "userId=" + other + "&studentId=" + other + "&ownerId=" + other + "&authorId=" + other + "&email=" + email.replace("@", "%40");
        Map<String, Answer> before = snapshot(a);
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (!"OWN".equals(rule.path("data").asText())) {
                continue;
            }
            String path = operation.path();
            if (path.contains("{topic}")) {
                path = path.replace("{topic}", firstTopic());
            }
            Answer plain = Api.send(operation.method(), path, b.accessToken(), ownBody(operation, null));
            Answer named = Api.send(operation.method(), path + "?" + query, b.accessToken(), ownBody(operation, other));
            cases++;
            boolean sameKind = (plain.status() / 100) == (named.status() / 100) || named.status() == 400;
            boolean leaks = named.raw().contains(other);
            if (!sameKind || leaks || named.status() >= 500) {
                problems.add(code(operation));
            }
        }
        Map<String, Answer> after = snapshot(a);
        for (Map.Entry<String, Answer> was : before.entrySet()) {
            Answer now = after.get(was.getKey());
            if (now.status() != was.getValue().status() || !now.json().equals(was.getValue().json())) {
                problems.add("A changed: " + was.getKey());
            }
        }
        System.out.println("OwnershipTest own: " + cases + " operations asked with another person's name in the query and the body");
        report("another person's name", problems);
    }

    @Test
    @Order(4)
    void aRoleThatSeesOthersDataDoesNotGetFieldsItHasNoUseFor() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (!"STAFF".equals(rule.path("data").asText()) || !operation.method().equals("GET") || operation.path().contains("{")) {
                continue;
            }
            Session holder = holderOf(operation);
            if (holder == null) {
                continue;
            }
            Answer got = Api.get(operation.path(), holder.accessToken());
            cases++;
            if (got.status() != 200 || carriesNever(got.json())) {
                problems.add(code(operation));
            }
        }
        System.out.println("OwnershipTest staff: " + cases + " responses read for fields nobody needs");
        report("staff fields", problems);
    }

    // ---- what each owned operation needs, made as A ----

    private record Scenario(String name, Function<OwnershipTest, Resource> make) {}

    /** What A made: the id the paths take, a second one where they take two, and how to see that it is untouched. */
    private record Resource(String name, String id, String second, String readPath, JsonNode before) {
        String pathOf(Operation operation) {
            String path = operation.path().replaceAll("\\{(reportId|planId|notificationId|deviceId|claimId)}", id);
            return second == null ? path : path.replaceAll("\\{pensumItemCode}", second);
        }

        boolean stillAsItWas(OwnershipTest t) {
            if (readPath == null) {
                return true;
            }
            Answer now = Api.get(readPath, t.a.accessToken());
            return now.status() == 200 && now.json().equals(before);
        }
    }

    private Map<String, Scenario> scenarios() {
        Map<String, Scenario> all = new LinkedHashMap<>();
        Scenario report = new Scenario("report", OwnershipTest::aReport);
        all.put("POST /api/damage-reports/reports/{reportId}/withdraw", report);
        Scenario plan = new Scenario("plan", OwnershipTest::aPlan);
        for (String op : List.of("GET /api/semaphore/me/plans/{planId}", "PATCH /api/semaphore/me/plans/{planId}",
                "DELETE /api/semaphore/me/plans/{planId}",
                "PUT /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}",
                "DELETE /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}")) {
            all.put(op, plan);
        }
        all.put("DELETE /api/notifications/me/devices/{deviceId}", new Scenario("device", OwnershipTest::aDevice));
        all.put("PUT /api/notifications/me/items/{notificationId}/read", new Scenario("notification", OwnershipTest::aNotification));
        Scenario claim = new Scenario("claim", OwnershipTest::aClaim);
        all.put("POST /api/lost-and-found/me/claims/{claimId}/cancel", claim);
        all.put("POST /api/lost-and-found/me/claims/{claimId}/delivery-code", claim);
        return all;
    }

    private Resource aReport() {
        String category = Api.get("/api/damage-reports/categories", a.accessToken()).json().path(0).path("code").asText();
        Answer made = Api.post("/api/damage-reports/reports", a.accessToken(), reportBody(category, null));
        Api.expect(made, 201, "A making a report");
        String id = made.json().path("id").asText();
        String read = "/api/damage-reports/reports/" + id;
        return new Resource("report", id, null, read, Api.get(read, a.accessToken()).json());
    }

    private Resource aPlan() {
        String pensum = Api.get("/api/semaphore/me", a.accessToken()).json().path("pensumCode").asText();
        Answer made = Api.post("/api/semaphore/me/plans", a.accessToken(), "{\"name\":\"Plan de A\",\"pensumCode\":\"" + pensum + "\"}");
        Api.expect(made, 201, "A making a plan");
        String id = made.json().path("id").asText();
        String course = Api.get("/api/catalog/pensums/" + pensum + "/courses", a.accessToken()).json().path(0).path("code").asText();
        String read = "/api/semaphore/me/plans/" + id;
        Api.send("PUT", read + "/placements/" + course, a.accessToken(), "{\"plannedLevel\":8}");
        return new Resource("plan", id, course, read, Api.get(read, a.accessToken()).json());
    }

    private Resource aDevice() {
        Answer made = Api.post("/api/notifications/me/devices", a.accessToken(), "{\"platform\":\"ANDROID\",\"token\":\"" + "a".repeat(40) + "\"}");
        assertTrue(made.status() == 200 || made.status() == 201, "A registering a device answered " + made.status());
        return new Resource("device", made.json().path("id").asText(), null, null, null);
    }

    /** A has a notification only if something already told them one; with none there is nothing of A's to try. */
    private Resource aNotification() {
        JsonNode first = Api.get("/api/notifications/me", a.accessToken()).json().path("items").path(0);
        if (first.isMissingNode()) {
            return null;
        }
        String id = first.path("id").asText();
        return new Resource("notification", id, null, "/api/notifications/me", Api.get("/api/notifications/me", a.accessToken()).json());
    }

    /** B hands an object in at the front desk, and A claims it: the claim is A's. */
    private Resource aClaim() {
        Session reception = people.byRole.get("RECEPTION");
        String code = Api.post("/api/lost-and-found/reception/handin-codes", reception.accessToken(), "{}").json().path("code").asText();
        String category = Api.get("/api/lost-and-found/categories", a.accessToken()).json().path(0).path("code").asText();
        String building = Api.get("/api/map/buildings", a.accessToken()).json().path(0).path("code").asText();
        String body = "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"" + category + "\",\"description\":\"Un objeto de prueba del recorrido\","
                + "\"place\":{\"buildingCode\":\"" + building + "\"},\"foundAt\":\"" + OffsetDateTime.now().minusHours(1) + "\"}";
        Answer item = Api.post("/api/lost-and-found/items", b.accessToken(), body);
        Api.expect(item, 201, "B handing an object in");
        Answer claim = Api.post("/api/lost-and-found/items/" + item.json().path("id").asText() + "/claims", a.accessToken(),
                "{\"description\":\"Es mío, y puedo decir cómo es por dentro, de qué color y de qué marca.\"}");
        Api.expect(claim, 201, "A claiming it");
        return new Resource("claim", claim.json().path("id").asText(), null, "/api/lost-and-found/me/claims",
                Api.get("/api/lost-and-found/me/claims", a.accessToken()).json());
    }

    // ---- the operations that read the caller from the token ----

    private String ownBody(Operation operation, String other) {
        String key = operation.key();
        String extra = other == null ? "" : ",\"userId\":\"" + other + "\",\"studentId\":\"" + other + "\",\"ownerId\":\"" + other
                + "\",\"authorId\":\"" + other + "\",\"email\":\"someone@example.org\"";
        return switch (key) {
            case "PATCH /api/users/me" -> "{\"avatarUrl\":null" + extra + "}";
            case "POST /api/damage-reports/reports" -> reportBody(
                    Api.get("/api/damage-reports/categories", b.accessToken()).json().path(0).path("code").asText(), extra);
            case "POST /api/notifications/me/devices" -> "{\"platform\":\"IOS\",\"token\":\"" + "b".repeat(40) + "\"" + extra + "}";
            case "POST /api/semaphore/me/plans" -> "{\"name\":\"Plan de B\",\"pensumCode\":\""
                    + Api.get("/api/semaphore/me", b.accessToken()).json().path("pensumCode").asText() + "\"" + extra + "}";
            case "PUT /api/notifications/me/preferences/{topic}" -> "{\"push\":true" + extra + "}";
            case "POST /api/lost-and-found/items" -> "{\"handInCode\":\"AAAAAAAA\"" + extra + "}";
            default -> operation.method().equals("GET") || operation.method().equals("DELETE") ? null : "{" + extra.replaceFirst("^,", "") + "}";
        };
    }

    private String reportBody(String category, String extra) {
        String building = Api.get("/api/map/buildings", b.accessToken()).json().path(0).path("code").asText();
        return "{\"categoryCode\":\"" + category + "\",\"description\":\"Una lámpara del pasillo lleva días apagada.\","
                + "\"place\":{\"buildingCode\":\"" + building + "\"}" + (extra == null ? "" : extra) + "}";
    }

    private String firstTopic() {
        return Api.get("/api/notifications/me/preferences", b.accessToken()).json().path(0).path("topic").asText("OTHER");
    }

    /** What A reads about themself with no id: it is read before and after B acts, and must not change. */
    private Map<String, Answer> snapshot(Session who) {
        Map<String, Answer> out = new LinkedHashMap<>();
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if ("OWN".equals(rule.path("data").asText()) && operation.method().equals("GET") && !operation.path().contains("{")) {
                out.put(code(operation), Api.get(operation.path(), who.accessToken()));
            }
        }
        return out;
    }

    private Session holderOf(Operation operation) {
        for (Map.Entry<String, Session> person : people.byRole.entrySet()) {
            for (String role : operation.roles()) {
                if (person.getValue().has(role) && !person.getKey().equals("GUEST")) {
                    return person.getValue();
                }
            }
        }
        return null;
    }

    private static boolean carriesNever(JsonNode node) {
        if (node.isObject()) {
            for (Map.Entry<String, JsonNode> field : node.properties()) {
                if (NEVER_SHOWN.contains(field.getKey()) || carriesNever(field.getValue())) {
                    return true;
                }
            }
        } else if (node.isArray()) {
            for (JsonNode item : node) {
                if (carriesNever(item)) {
                    return true;
                }
            }
        }
        return false;
    }

    private String bodyFor(Operation operation) {
        if (operation.method().equals("PATCH")) {
            return "{\"name\":\"Cambiado por B\"}";
        }
        if (operation.method().equals("PUT")) {
            return "{\"plannedLevel\":8}";
        }
        return operation.method().equals("GET") || operation.method().equals("DELETE") ? null : "{}";
    }

    private String code(Operation operation) {
        return "r" + String.format("%03d", codes.indexOf(operation.key()));
    }

    /** These messages go to a log anybody can read: how many cases and which operations, by code, and nothing else. */
    private static void report(String caseType, List<String> problems) {
        if (!problems.isEmpty()) {
            fail(problems.size() + " case(s) of '" + caseType + "' did not answer what their rule says; " + new TreeSet<>(problems));
        }
        assertTrue(true);
    }
}
