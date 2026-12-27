package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Instant;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * An object from the person who found it to its owner, through Reception: handed in with Reception's code, claimed,
 * confirmed and delivered with the owner's code. On the way, what only Reception may do is asked by the others too,
 * and nobody sees what is somebody else's.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class LostAndFoundJourneyTest {

    private static final String BASE = "/api/lost-and-found";
    private static final String CLAIM = "{\"description\":\"Es mio, un llavero azul con tres llaves y un muneco.\"}";

    private Session admin;
    private Session reception;
    private Session finder;
    private Session owner;
    private String handInCode;
    private String itemId;
    private String claimId;

    @BeforeAll
    void signIn() {
        admin = Api.signIn("administrativo");
        reception = People.given(admin, "recepcion", "ROLE_STAFF", "ROLE_RECEPTION");
        // Not the two students OwnershipTest watches: the desk's moves send notices to whoever is in them, some
        // time later, and a notice that lands in the middle of that test reads there as something changed.
        finder = Api.signIn("profesor");
        owner = People.given(admin, "personal", "ROLE_STAFF", null);
    }

    @Test
    @Order(1)
    void theFinderHandsAnObjectInWithACodeFromReception() {
        Answer code = Api.post(BASE + "/reception/handin-codes", reception.accessToken(), null);
        Api.expect(code, 201, "Reception making a hand-in code");
        handInCode = code.json().path("code").asText();
        Answer handedIn = Api.post(BASE + "/items", finder.accessToken(), handIn(handInCode));
        Api.expect(handedIn, 201, "the finder handing the object in");
        itemId = handedIn.json().path("id").asText();
        assertEquals("IN_STORAGE", handedIn.json().path("status").asText());
    }

    @Test
    @Order(2)
    void theOwnerSeesItWithoutItsDescriptionAndClaimsIt() {
        assertNotNull(itemId, "no object from the step before");
        JsonNode listed = find(list(owner, BASE + "/items?limit=50"), itemId);
        assertNotNull(listed, "the object is listed");
        assertFalse(listed.has("description"), "Only Reception reads what the finder wrote");
        assertFalse(listed.has("handedInBy") || listed.has("handedInByEmail"), "nor who handed it in");
        Answer claim = Api.post(BASE + "/items/" + itemId + "/claims", owner.accessToken(), CLAIM);
        Api.expect(claim, 201, "the owner claiming it");
        claimId = claim.json().path("id").asText();
    }

    @Test
    @Order(3)
    void receptionConfirmsAndDeliversWithTheOwnersCode() {
        assertNotNull(claimId, "no claim from the step before");
        Api.expect(Api.post(BASE + "/reception/claims/" + claimId + "/confirm", reception.accessToken(), null), 200,
                "Reception confirming the claim");
        Answer code = Api.post(BASE + "/me/claims/" + claimId + "/delivery-code", owner.accessToken(), null);
        Api.expect(code, 201, "the owner asking for the delivery code");
        String body = "{\"code\":\"" + code.json().path("code").asText() + "\"}";
        Answer delivered = Api.post(BASE + "/reception/deliveries", reception.accessToken(), body);
        Api.expect(delivered, 200, "Reception closing the delivery");
        assertEquals("DELIVERED", delivered.json().path("item").path("status").asText());
        assertEquals("COMPLETED", find(list(owner, BASE + "/me/claims?limit=50"), claimId).path("status").asText());
        assertNull(find(list(owner, BASE + "/items?limit=50"), itemId), "a delivered object is no longer listed");
        Api.expect(Api.post(BASE + "/reception/deliveries", reception.accessToken(), body), 403, "the same delivery code again");
    }

    @Test
    @Order(4)
    void onlyReceptionWorksTheDesk() {
        assertNotNull(claimId, "no claim from the steps before");
        for (String path : new String[] {"/reception/items", "/reception/claims", "/reception/items/" + itemId + "/history"}) {
            Api.expect(Api.get(BASE + path, reception.accessToken()), 200, "Reception asking " + path);
            Api.expect(Api.get(BASE + path, finder.accessToken()), 403, "the finder asking " + path);
            Api.expect(Api.get(BASE + path, admin.accessToken()), 403, "an administrator without the permission asking " + path);
        }
        Api.expect(Api.post(BASE + "/reception/handin-codes", owner.accessToken(), null), 403, "the owner making a hand-in code");
        Api.expect(Api.post(BASE + "/items", finder.accessToken(), handIn(handInCode)), 403, "a hand-in code used again");
    }

    @Test
    @Order(5)
    void nobodyTouchesWhatIsSomebodyElses() {
        assertNotNull(claimId, "no claim from the steps before");
        assertNull(find(list(finder, BASE + "/me/claims?limit=50"), claimId), "the claim is not in another person's list");
        assertNotNull(find(list(finder, BASE + "/me/handed-in?limit=50"), itemId), "what they handed in is in theirs");
        assertNull(find(list(owner, BASE + "/me/handed-in?limit=50"), itemId), "and not in the owner's");
        Api.expect(Api.post(BASE + "/me/claims/" + claimId + "/cancel", finder.accessToken(), null), 404,
                "another person cancelling the claim");
        Api.expect(Api.post(BASE + "/me/claims/" + claimId + "/delivery-code", finder.accessToken(), null), 404,
                "another person asking for its delivery code");
    }

    /** Two people say one object is theirs. Reception releases the first confirmation and gives it to the other. */
    @Test
    @Order(6)
    void twoPeopleClaimOneObjectAndOnlyTheirOwnCodeServesEachOne() {
        Session rival = People.given(admin, "mantenimiento", "ROLE_STAFF", "ROLE_MAINTENANCE");
        Answer handedIn = Api.post(BASE + "/items", finder.accessToken(), handIn(newHandInCode()));
        Api.expect(handedIn, 201, "handing a second object in");
        String item = handedIn.json().path("id").asText();
        String theirs = claim(rival, item);
        String mine = claim(owner, item);
        assertNull(find(list(owner, BASE + "/me/claims?limit=50"), theirs), "one claimant does not see the other's claim");
        assertNull(find(list(rival, BASE + "/me/claims?limit=50"), mine), "in either direction");

        confirm(theirs);
        Api.expect(Api.post(BASE + "/reception/claims/" + mine + "/confirm", reception.accessToken(), null), 409,
                "confirming a second claim on a reserved object");
        Api.expect(Api.post(BASE + "/me/claims/" + theirs + "/delivery-code", owner.accessToken(), null), 404,
                "asking for the other claimant's code");
        String theirCode = deliveryCode(rival, theirs);
        Api.expect(Api.post(BASE + "/reception/claims/" + theirs + "/release", reception.accessToken(),
                "{\"reason\":\"Confirmada por error.\"}"), 200, "Reception releasing the first claim");

        confirm(mine);
        Api.expect(Api.post(BASE + "/reception/deliveries", reception.accessToken(), "{\"code\":\"" + theirCode + "\"}"), 403,
                "the other claimant's code, once the object is for somebody else");
        Api.expect(Api.post(BASE + "/me/claims/" + theirs + "/delivery-code", rival.accessToken(), null), 409,
                "a released claim gets no code");
        Answer delivered = Api.post(BASE + "/reception/deliveries", reception.accessToken(),
                "{\"code\":\"" + deliveryCode(owner, mine) + "\"}");
        Api.expect(delivered, 200, "delivering to the owner of the confirmed claim");
        assertEquals(mine, delivered.json().path("claimId").asText(), "the delivery closes the claim the code was for");
    }

    private String newHandInCode() {
        Answer code = Api.post(BASE + "/reception/handin-codes", reception.accessToken(), null);
        Api.expect(code, 201, "Reception making a hand-in code");
        return code.json().path("code").asText();
    }

    private static String claim(Session who, String item) {
        Answer claim = Api.post(BASE + "/items/" + item + "/claims", who.accessToken(), CLAIM);
        Api.expect(claim, 201, "claiming the object");
        return claim.json().path("id").asText();
    }

    private void confirm(String claim) {
        Api.expect(Api.post(BASE + "/reception/claims/" + claim + "/confirm", reception.accessToken(), null), 200,
                "Reception confirming a claim");
    }

    private static String deliveryCode(Session who, String claim) {
        Answer code = Api.post(BASE + "/me/claims/" + claim + "/delivery-code", who.accessToken(), null);
        Api.expect(code, 201, "asking for the delivery code");
        return code.json().path("code").asText();
    }

    private static String handIn(String code) {
        return "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"KEYS\",\"description\":\"Llavero azul con tres llaves.\","
                + "\"place\":{\"buildingCode\":\"EC\"},\"foundAt\":\"" + Instant.now().minusSeconds(60) + "\"}";
    }

    private static JsonNode list(Session who, String path) {
        Answer answer = Api.get(path, who.accessToken());
        Api.expect(answer, 200, "listing " + path.substring(0, path.indexOf('?')));
        return answer.json().path("items");
    }

    private static JsonNode find(JsonNode entries, String id) {
        for (JsonNode entry : entries) {
            if (id.equals(entry.path("id").asText())) {
                return entry;
            }
        }
        return null;
    }
}
