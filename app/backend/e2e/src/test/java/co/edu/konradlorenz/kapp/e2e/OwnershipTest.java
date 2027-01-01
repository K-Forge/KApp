package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.InputStream;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * A valid session asking for another person's data. Two students, A and B: B reads, changes and deletes what A
 * really made, by its real id, and A's data must stay as it was; B sends A's identity in the query and the body of
 * the operations that read the caller from the token, and must get what B would get without it.
 *
 * Every rule of `access-rules.json` says whose data it touches (`data`). A case that cannot be tried fails: nothing
 * here passes by being skipped. A message says how many cases and which operations, by code (`rNNN`), and never an
 * id, a body or a token; where a field of a response is named, it is a field of the public contract.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class OwnershipTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final List<String> KINDS = List.of("OWN", "OWNED", "STAFF", "SHARED");

    private List<Operation> operations;
    private Map<String, JsonNode> rules;
    private List<String> codes;
    private People people;
    private Session a;
    private Session b;
    /** What A holds before B tries anything: ids of a report, a plan, a claim and an unread notification. */
    private String reportId;
    private String planId;
    private String planCourse;
    private String claimId;
    private String notificationId;
    private String itemOfBId;
    private Set<String> aIdentity = new TreeSet<>();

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
        Session reception = people.byRole.get("RECEPTION");

        JsonNode profile = Api.get("/api/users/me", a.accessToken()).json();
        aIdentity.add(a.userId());
        profile.properties().forEach(f -> {
            String key = f.getKey().toLowerCase();
            if (f.getValue().isTextual() && (key.endsWith("mail") || key.contains("name")) && f.getValue().asText().length() > 3) {
                aIdentity.add(f.getValue().asText());
            }
        });

        // A report, a plan and a preference of A's own.
        Answer report = Api.post("/api/damage-reports/reports", a.accessToken(), reportBody(a, null, 0));
        Api.expect(report, 201, "A making a report");
        reportId = report.json().path("id").asText();
        String pensum = Api.get("/api/semaphore/me", a.accessToken()).json().path("pensumCode").asText();
        Answer plan = Api.post("/api/semaphore/me/plans", a.accessToken(), "{\"name\":\"Plan de A\",\"pensumCode\":\"" + pensum + "\"}");
        Api.expect(plan, 201, "A making a plan");
        planId = plan.json().path("id").asText();
        // Only an elective slot takes a placement; B is refused at the plan before the slot is looked at.
        planCourse = first(Api.get("/api/catalog/pensums/" + pensum + "/courses?isElectiveSlot=true", a.accessToken()).json())
                .path("pensumItemCode").asText("SLOT");

        // An object A handed in (shared data), one B handed in that A claims, and one whose claim Reception rejects.
        handIn(reception, a);
        Answer ofB = handIn(reception, b);
        itemOfBId = ofB.json().path("id").asText();
        claimId = claim(ofB.json().path("id").asText());
        Answer second = handIn(reception, b);
        String rejected = claim(second.json().path("id").asText());
        Api.expect(Api.post("/api/lost-and-found/reception/claims/" + rejected + "/reject", reception.accessToken(),
                "{\"reason\":\"No coincide con lo guardado.\"}"), 200, "Reception rejecting a claim of A's");
        notificationId = waitForNotification();
        // After the notice has arrived, so that turning a topic off cannot be what kept it away.
        Api.expect(Api.put("/api/notifications/me/preferences/" + unlockedTopic(), a.accessToken(), "{\"push\":false}"), 200,
                "A turning a topic off");
    }

    // ---- 1: nothing is left unsaid ----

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
            if (!KINDS.contains(data) || "STAFF".equals(data) && !rule.path("personal").isObject()
                    || "OWNED".equals(data) && !owned().containsKey(operation.key())) {
                problems.add(code(operation));
            }
            if ("STAFF".equals(data)) {
                rule.path("personal").properties().forEach(f -> {
                    if (f.getValue().asText("").isBlank()) {
                        problems.add(code(operation));
                    }
                });
            }
        }
        report("classification", problems);
    }

    // ---- 2: what belongs to someone else, by its real id ----

    @Test
    @Order(2)
    void anotherPersonOfTheSameRoleCannotReadChangeOrDeleteWhatBelongsToSomeoneElse() {
        Answer device = Api.post("/api/notifications/me/devices", a.accessToken(), "{\"platform\":\"ANDROID\",\"token\":\"" + "a".repeat(40) + "\"}");
        assertTrue(device.status() == 200 || device.status() == 201, "A registering a device answered " + device.status());
        String deviceId = device.json().path("id").asText();
        Map<String, JsonNode> before = new LinkedHashMap<>();
        for (String read : List.of("/api/damage-reports/reports/" + reportId, "/api/semaphore/me/plans/" + planId,
                "/api/lost-and-found/me/claims", "/api/notifications/me")) {
            before.put(read, Api.get(read, a.accessToken()).json());
        }
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            if (!"OWNED".equals(rules.get(operation.key()).path("data").asText())) {
                continue;
            }
            String path = operation.path().replace("{reportId}", reportId).replace("{planId}", planId)
                    .replace("{pensumItemCode}", planCourse).replace("{claimId}", claimId)
                    .replace("{notificationId}", notificationId).replace("{deviceId}", deviceId);
            cases++;
            // Removing a device is idempotent: it answers 204 whether the device was there or not, and A's stays (read below).
            int expected = operation.method().equals("DELETE") && operation.path().contains("/devices/") ? 204 : 404;
            if (Api.send(operation.method(), path, b.accessToken(), bodyFor(operation)).status() != expected) {
                problems.add(code(operation));
            }
        }
        for (Map.Entry<String, JsonNode> was : before.entrySet()) {
            Answer now = Api.get(was.getKey(), a.accessToken());
            if (now.status() != 200 || !now.json().equals(was.getValue())) {
                problems.add("A's " + (was.getKey().startsWith("/api/damage") ? "report" : was.getKey().contains("plans") ? "plan"
                        : was.getKey().contains("claims") ? "claim" : "inbox") + " changed");
            }
        }
        // A device is not read back anywhere: A removing it is the proof it was still there.
        if (Api.delete("/api/notifications/me/devices/" + deviceId, a.accessToken()).status() / 100 != 2) {
            problems.add("A's device changed");
        }
        System.out.println("OwnershipTest owned: " + cases + " cases asked");
        report("owned by someone else", problems);
    }

    // ---- 3: what the token says, read ----

    @Test
    @Order(3)
    void whatTheTokenSaysIsNotChangedByWhoElseTheRequestNamesWhenReading() {
        String query = namingA();
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (!"OWN".equals(rule.path("data").asText()) || !operation.method().equals("GET")) {
                continue;
            }
            String path = withRequired(operation);
            Answer mine = Api.get(path, a.accessToken());
            Answer plain = Api.get(path, b.accessToken());
            Answer named = Api.get(path + (path.contains("?") ? "&" : "?") + query, b.accessToken());
            cases++;
            if (plain.status() != 200 || !Leaks.same(plain, named)) {
                problems.add(code(operation));
            }
            // If A's and B's answers are the same, getting A's would look like getting B's: nothing is proved.
            if (Leaks.same(mine, plain)) {
                problems.add(code(operation) + " not told apart");
            }
        }
        System.out.println("OwnershipTest own (reading): " + cases + " operations asked with another person's name in the query");
        report("another person's name, reading", problems);
    }

    // ---- 4: what the token says, written ----

    @Test
    @Order(4)
    void whatTheTokenSaysIsNotChangedByWhoElseTheRequestNamesWhenWriting() {
        String other = a.userId();
        String query = namingA();
        Map<String, Answer> before = snapshot(a);
        List<String> problems = new ArrayList<>();
        List<String> made = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (!"OWN".equals(rule.path("data").asText()) || operation.method().equals("GET")) {
                continue;
            }
            String path = operation.path().replace("{topic}", unlockedTopic());
            Answer plain = Api.send(operation.method(), path, b.accessToken(), ownBody(operation, null));
            Answer named = Api.send(operation.method(), path + "?" + query, b.accessToken(), ownBody(operation, other));
            cases++;
            if (plain.status() / 100 != 2 || !(named.status() / 100 == 2 || named.status() == 400)) {
                problems.add(code(operation));
                continue;
            }
            for (Answer got : List.of(plain, named)) {
                if (got.status() / 100 == 2 && got.json().path("id").isTextual()) {
                    made.add(got.json().path("id").asText());
                }
            }
        }
        // What B made is B's, and A's lists do not have it; what A holds is as it was.
        Map<String, Answer> after = snapshot(a);
        for (Map.Entry<String, Answer> was : before.entrySet()) {
            Answer now = after.get(was.getKey());
            if (now.status() != was.getValue().status() || !now.json().equals(was.getValue().json())) {
                problems.add(was.getKey() + " of A changed");
            }
            for (String id : made) {
                if (now.raw().contains(id)) {
                    problems.add(was.getKey() + " of A lists what B made");
                }
            }
        }
        for (String list : List.of("/api/damage-reports/me/reports", "/api/lost-and-found/me/handed-in", "/api/semaphore/me/plans")) {
            String mineRaw = Api.get(list, b.accessToken()).raw();
            if (made.stream().noneMatch(mineRaw::contains)) {
                problems.add(list + " of B does not have what B made");
            }
        }
        System.out.println("OwnershipTest own (writing): " + cases + " operations asked with another person's name, " + made.size() + " things made");
        report("another person's name, writing", problems);
    }

    // ---- 5: data everybody sees does not say whose it is ----

    @Test
    @Order(5)
    void dataEverybodySeesDoesNotSayWhoseItIs() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        List<String> reads = List.of("/api/damage-reports/reports", "/api/damage-reports/reports/" + reportId, "/api/lost-and-found/items");
        for (String read : reads) {
            Answer got = Api.get(read, b.accessToken());
            cases++;
            if (got.status() != 200 || !Leaks.hasContent(got.json()) || Leaks.mentions(got, aIdentity)) {
                problems.add(read.replace(reportId, "{id}"));
            }
        }
        System.out.println("OwnershipTest shared: " + cases + " reads looked at for whose they are");
        report("shared data", problems);
    }

    // ---- 6: a role that sees others' data sees what it needs ----

    @Test
    @Order(6)
    void aRoleThatSeesOthersDataGetsSomethingAndOnlyTheFieldsItsRuleWrites() {
        List<String> problems = new ArrayList<>();
        int cases = 0;
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if (!"STAFF".equals(rule.path("data").asText()) || !operation.method().equals("GET")) {
                continue;
            }
            Session holder = holderOf(operation);
            String path = operation.path().replace("{userId}", a.userId()).replace("{reportId}", reportId).replace("{itemId}", itemOfBId);
            if (holder == null || path.contains("{")) {
                problems.add(code(operation));
                continue;
            }
            Answer got = Api.get(path, holder.accessToken());
            cases++;
            if (got.status() != 200 || !Leaks.hasContent(got.json())) {
                problems.add(code(operation));
                continue;
            }
            for (String key : Leaks.personalKeys(got.json())) {
                if (!rule.path("personal").has(key)) {
                    problems.add(code(operation) + ":" + key);
                }
            }
        }
        System.out.println("OwnershipTest staff: " + cases + " responses read for fields nobody needs");
        report("staff fields", problems);
    }

    // ---- what each owned operation touches ----

    private Map<String, String> owned() {
        Map<String, String> all = new LinkedHashMap<>();
        for (String op : List.of("POST /api/damage-reports/reports/{reportId}/withdraw", "GET /api/semaphore/me/plans/{planId}",
                "PATCH /api/semaphore/me/plans/{planId}", "DELETE /api/semaphore/me/plans/{planId}",
                "PUT /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}",
                "DELETE /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}",
                "DELETE /api/notifications/me/devices/{deviceId}", "PUT /api/notifications/me/items/{notificationId}/read",
                "POST /api/lost-and-found/me/claims/{claimId}/cancel", "POST /api/lost-and-found/me/claims/{claimId}/delivery-code")) {
            all.put(op, op);
        }
        return all;
    }

    private String bodyFor(Operation operation) {
        return switch (operation.method()) {
            case "PATCH" -> "{\"name\":\"Cambiado por B\"}";
            case "PUT" -> "{\"plannedLevel\":8}";
            case "GET", "DELETE" -> null;
            default -> "{}";
        };
    }

    // ---- bodies that are valid, for B ----

    private String ownBody(Operation operation, String other) {
        String extra = other == null ? "" : ",\"userId\":\"" + other + "\",\"studentId\":\"" + other + "\",\"ownerId\":\"" + other
                + "\",\"authorId\":\"" + other + "\",\"email\":\"someone@example.org\"";
        return switch (operation.key()) {
            case "PATCH /api/users/me" -> "{\"avatarUrl\":null" + extra + "}";
            case "POST /api/damage-reports/reports" -> reportBody(b, extra, other == null ? 0 : 1);
            case "POST /api/notifications/me/devices" -> "{\"platform\":\"IOS\",\"token\":\"" + "b".repeat(40) + "\"" + extra + "}";
            case "POST /api/semaphore/me/plans" -> "{\"name\":\"Plan de B\",\"pensumCode\":\""
                    + Api.get("/api/semaphore/me", b.accessToken()).json().path("pensumCode").asText() + "\"" + extra + "}";
            case "PUT /api/notifications/me/preferences/{topic}" -> "{\"push\":true" + extra + "}";
            case "POST /api/lost-and-found/items" -> handInBody(people.byRole.get("RECEPTION"), extra);
            default -> "{" + extra.replaceFirst("^,", "") + "}";
        };
    }

    /** `which` picks the category, so that two reports of the same person are not taken for one sent twice. */
    private String reportBody(Session who, String extra, int which) {
        JsonNode categories = Api.get("/api/damage-reports/categories", who.accessToken()).json().path("items");
        String category = categories.path(Math.min(which, Math.max(0, categories.size() - 1))).path("code").asText();
        String building = first(Api.get("/api/map/buildings", who.accessToken()).json()).path("code").asText();
        return "{\"categoryCode\":\"" + category + "\",\"description\":\"Una lámpara del pasillo lleva días apagada.\","
                + "\"place\":{\"buildingCode\":\"" + building + "\"}" + (extra == null ? "" : extra) + "}";
    }

    private String handInBody(Session reception, String extra) {
        String code = Api.post("/api/lost-and-found/reception/handin-codes", reception.accessToken(), "{}").json().path("code").asText();
        String category = first(Api.get("/api/lost-and-found/categories", b.accessToken()).json()).path("code").asText();
        String building = first(Api.get("/api/map/buildings", b.accessToken()).json()).path("code").asText();
        return "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"" + category + "\",\"description\":\"Un objeto de prueba del recorrido\","
                + "\"place\":{\"buildingCode\":\"" + building + "\"},\"foundAt\":\"" + OffsetDateTime.now().minusHours(1) + "\""
                + (extra == null ? "" : extra) + "}";
    }

    private Answer handIn(Session reception, Session by) {
        Answer item = Api.post("/api/lost-and-found/items", by.accessToken(), handInBody(reception, null));
        Api.expect(item, 201, "somebody handing an object in");
        return item;
    }

    private String claim(String itemId) {
        Answer claim = Api.post("/api/lost-and-found/items/" + itemId + "/claims", a.accessToken(),
                "{\"description\":\"Es mío, y puedo decir cómo es por dentro, de qué color y de qué marca.\"}");
        Api.expect(claim, 201, "A claiming an object");
        return claim.json().path("id").asText();
    }

    /** The outbox delivers on its own time: wait, with a limit, for the notice of the rejection to reach A's inbox. */
    private String waitForNotification() throws InterruptedException {
        for (int i = 0; i < 40; i++) {
            JsonNode first = Api.get("/api/notifications/me", a.accessToken()).json().path("items").path(0);
            if (!first.isMissingNode()) {
                return first.path("id").asText();
            }
            Thread.sleep(2000);
        }
        throw new AssertionError("No notification reached A's inbox in 80 seconds");
    }

    // ---- small helpers ----

    private String namingA() {
        return "userId=" + a.userId() + "&studentId=" + a.userId() + "&ownerId=" + a.userId() + "&authorId=" + a.userId()
                + "&email=" + aIdentity.stream().filter(v -> v.contains("@")).findFirst().orElse("a@example.org").replace("@", "%40");
    }

    private String withRequired(Operation operation) {
        // A day with classes for both students: the fifth Monday of the period, whatever the date the test runs on.
        if (operation.path().endsWith("/day") || operation.path().endsWith("/week")) {
            // The university's date, as schedule-service reads it: the runner is on UTC, a day ahead from 7 p.m. in
            // Bogotá, and on 30 June and 31 December that is already the next period, with no timetable.
            LocalDate today = LocalDate.now(java.time.ZoneId.of("America/Bogota"));
            LocalDate from = today.getMonthValue() <= 6 ? LocalDate.of(today.getYear(), 2, 1) : LocalDate.of(today.getYear(), 7, 25);
            return operation.path() + "?date=" + from.with(java.time.temporal.TemporalAdjusters.nextOrSame(java.time.DayOfWeek.MONDAY)).plusWeeks(4);
        }
        return operation.path();
    }

    private String unlockedTopic() {
        for (JsonNode topic : Api.get("/api/notifications/me/preferences", b.accessToken()).json().path("topics")) {
            if (!topic.path("locked").asBoolean()) {
                return topic.path("topic").asText();
            }
        }
        throw new AssertionError("There is no topic a person can turn off");
    }

    /** What A reads about themself with no id: read before and after B acts, and it must not change. */
    private Map<String, Answer> snapshot(Session who) {
        Map<String, Answer> out = new LinkedHashMap<>();
        for (Operation operation : operations) {
            JsonNode rule = rules.get(operation.key());
            if ("OWN".equals(rule.path("data").asText()) && operation.method().equals("GET")) {
                out.put(code(operation), Api.get(withRequired(operation), who.accessToken()));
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

    /** The first of a list, whether the contract wraps the list in `items` or sends it bare. */
    private static JsonNode first(JsonNode list) {
        return (list.isArray() ? list : list.path("items")).path(0);
    }

    private String code(Operation operation) {
        return "r" + String.format("%03d", codes.indexOf(operation.key()));
    }

    /** These messages go to a log anybody can read: how many cases and which operations, by code, and nothing else. */
    private static void report(String caseType, List<String> problems) {
        if (!problems.isEmpty()) {
            fail(problems.size() + " case(s) of '" + caseType + "' did not answer what their rule says; " + new TreeSet<>(problems));
        }
    }
}
