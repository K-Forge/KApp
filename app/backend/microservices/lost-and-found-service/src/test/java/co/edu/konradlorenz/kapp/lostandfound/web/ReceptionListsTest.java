package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.test.web.servlet.MvcResult;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

@ExtendWith(OutputCaptureExtension.class)
class ReceptionListsTest extends AbstractLostAndFoundTest {

    private static final String FINDER = "finder-0000-4000-8000-000000000001";
    private static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";
    private static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void item(String id, ItemStatus status, int minute) {
        Instant at = T0.plusSeconds(60L * minute);
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero del finder", "EC", "Edificio Central", "P2", "Piso 2",
                null, null, at, "2026-12-20", status, FINDER, "finder@konradlorenz.edu.co", at));
    }

    private void claim(String id, String itemId, String who, String status, int minute, String reason) {
        Date at = Date.from(T0.plusSeconds(3600 + 60L * minute));
        Document d = new Document("_id", id).append("itemId", itemId).append("claimantId", who)
                .append("claimantEmail", who + "@konradlorenz.edu.co").append("description", WORDS)
                .append("status", status).append("attempt", 1).append("createdAt", at).append("updatedAt", at);
        if (reason != null) {
            d.append("rejectionReason", reason);
        }
        mongoTemplate.getCollection("claims").insertOne(d);
    }

    private MvcResult read(String url, org.springframework.test.web.servlet.request.RequestPostProcessor who) throws Exception {
        return mockMvc.perform(get(url).with(who)).andReturn();
    }

    private List<String> ids(MvcResult result) throws Exception {
        List<String> out = new ArrayList<>();
        read(result.getResponse().getContentAsString()).get("items").forEach(n -> out.add(n.get("id").asText()));
        return out;
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_ADMIN", "ROLE_GUEST"})
    void onlyReceptionReadsTheseLists(String role) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE, 0);
        assertThat(read("/api/lost-and-found/reception/items", caller(ANA, role)).getResponse().getStatus()).isEqualTo(403);
        assertThat(read("/api/lost-and-found/reception/claims", caller(ANA, role)).getResponse().getStatus()).isEqualTo(403);
    }

    @Test
    void receptionSeesEveryObjectWithItsDescriptionWhoHandedItInAndTheClaimsThatWait(CapturedOutput output) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE, 0);
        item("it-2", ItemStatus.RESERVED, 1);
        claim("c-1", "it-1", ANA, "PENDING", 0, null);
        claim("c-2", "it-1", LUIS, "PENDING", 1, null);
        claim("c-3", "it-1", "third", "REJECTED", 2, "No coincide el color.");

        MvcResult result = read("/api/lost-and-found/reception/items", reception());

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode items = read(result.getResponse().getContentAsString()).get("items");
        assertThat(ids(result)).containsExactly("it-2", "it-1");
        assertThat(items.get(0).get("pendingClaims").asInt()).isZero();
        assertThat(items.get(1).get("pendingClaims").asInt()).isEqualTo(2);
        assertThat(items.get(1).get("description").asText()).isEqualTo("Llavero del finder");
        assertThat(items.get(1).get("handedInBy").asText()).isEqualTo(FINDER);
        assertThat(items.get(1).get("handedInByEmail").asText()).isEqualTo("finder@konradlorenz.edu.co");
        assertThat(output.getAll()).doesNotContain("Llavero del finder", "finder@konradlorenz.edu.co", "muñeco");
    }

    @Test
    void theObjectsFilterByStatusAndCategory() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE, 0);
        item("it-2", ItemStatus.RESERVED, 1);
        item("it-3", ItemStatus.DELIVERED, 2);

        assertThat(ids(read("/api/lost-and-found/reception/items?status=RESERVED", reception()))).containsExactly("it-2");
        assertThat(ids(read("/api/lost-and-found/reception/items?status=DELIVERED", reception()))).containsExactly("it-3");
        assertThat(ids(read("/api/lost-and-found/reception/items?categoryCode=PHONE", reception()))).isEmpty();
        assertThat(read("/api/lost-and-found/reception/items?status=NOPE", reception()).getResponse().getStatus()).isEqualTo(400);
        assertThat(read("/api/lost-and-found/reception/items?limit=51", reception()).getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void theQueueIsPendingOldestFirstAndPagesWithoutRepeats() throws Exception {
        for (int i = 0; i < 5; i++) {
            item("it-" + i, ItemStatus.IN_STORAGE, i);
            claim("c-" + i, "it-" + i, ANA, "PENDING", i, null);
        }
        item("it-x", ItemStatus.IN_STORAGE, 9);
        claim("c-done", "it-x", ANA, "CANCELLED", 0, null);

        List<String> seen = new ArrayList<>();
        String cursor = null;
        for (int page = 0; page < 3; page++) {
            MvcResult result = read("/api/lost-and-found/reception/claims?limit=2" + (cursor == null ? "" : "&cursor=" + cursor), reception());
            seen.addAll(ids(result));
            JsonNode next = read(result.getResponse().getContentAsString()).get("nextCursor");
            cursor = next.isNull() ? null : next.asText();
        }
        assertThat(seen).containsExactly("c-0", "c-1", "c-2", "c-3", "c-4");
        assertThat(cursor).isNull();
    }

    @Test
    void otherStatesAreNewestFirstAndShowTheReasonAndBothDescriptions() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE, 0);
        item("it-2", ItemStatus.IN_STORAGE, 1);
        claim("c-1", "it-1", ANA, "REJECTED", 0, "Dice azul y es negro.");
        claim("c-2", "it-2", ANA, "REJECTED", 5, "No menciona la abolladura.");

        MvcResult result = read("/api/lost-and-found/reception/claims?status=REJECTED", reception());

        assertThat(ids(result)).containsExactly("c-2", "c-1");
        JsonNode first = read(result.getResponse().getContentAsString()).get("items").get(0);
        assertThat(first.get("rejectionReason").asText()).isEqualTo("No menciona la abolladura.");
        assertThat(first.get("claimDescription").asText()).isEqualTo(WORDS);
        assertThat(first.get("claimantEmail").asText()).isEqualTo(ANA + "@konradlorenz.edu.co");
        assertThat(first.get("item").get("description").asText()).isEqualTo("Llavero del finder");
    }

    @Test
    void aCursorBelongsToTheListAndTheFilterItWasIssuedFor() throws Exception {
        for (int i = 0; i < 3; i++) {
            item("it-" + i, ItemStatus.IN_STORAGE, i);
            claim("c-" + i, "it-" + i, ANA, "PENDING", i, null);
        }
        String claimsCursor = read(read("/api/lost-and-found/reception/claims?limit=1", reception()).getResponse()
                .getContentAsString()).get("nextCursor").asText();
        String itemsCursor = read(read("/api/lost-and-found/reception/items?limit=1", reception()).getResponse()
                .getContentAsString()).get("nextCursor").asText();

        assertThat(read("/api/lost-and-found/reception/claims?status=REJECTED&cursor=" + claimsCursor, reception())
                .getResponse().getStatus()).isEqualTo(400);
        assertThat(read("/api/lost-and-found/reception/claims?cursor=" + itemsCursor, reception())
                .getResponse().getStatus()).isEqualTo(400);
        assertThat(read("/api/lost-and-found/reception/items?status=RESERVED&cursor=" + itemsCursor, reception())
                .getResponse().getStatus()).isEqualTo(400);
    }
}
