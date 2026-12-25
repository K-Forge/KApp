package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

class ItemHistoryTest extends AbstractLostAndFoundTest {

    private static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void item(String id, ItemStatus status) {
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero", "EC", "Edificio Central", "P2", "Piso 2", null, null,
                T0, "2026-12-20", status, "finder-1", "finder@konradlorenz.edu.co", T0));
    }

    private void claim(String id, String itemId, String who, String status, Integer slot) {
        Document d = new Document("_id", id).append("itemId", itemId).append("claimantId", who)
                .append("claimantEmail", who + "@konradlorenz.edu.co").append("description", "Es mío, un llavero azul.")
                .append("status", status).append("attempt", 1).append("createdAt", java.util.Date.from(T0))
                .append("updatedAt", java.util.Date.from(T0));
        if (slot != null) {
            d.append("slot", slot);
        }
        mongoTemplate.getCollection("claims").insertOne(d);
    }

    @Test
    void theHistoryTellsWhatHappenedOldestFirstAndWhoDidIt() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        mockMvc.perform(post("/api/lost-and-found/reception/claims/c-1/confirm").with(reception())).andReturn();
        mockMvc.perform(post("/api/lost-and-found/reception/claims/c-1/release").contentType(MediaType.APPLICATION_JSON)
                .content("{\"reason\":\"No vino en una semana.\"}").with(reception())).andReturn();

        var result = mockMvc.perform(get("/api/lost-and-found/reception/items/it-1/history").with(reception())).andReturn();

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode body = read(result.getResponse().getContentAsString());
        assertThat(body.get("itemId").asText()).isEqualTo("it-1");
        List<String> types = new ArrayList<>();
        body.get("events").forEach(e -> types.add(e.get("type").asText()));
        assertThat(types).containsExactly("CLAIM_CONFIRMED", "CLAIM_RELEASED");
        JsonNode release = body.get("events").get(1);
        assertThat(release.get("reason").asText()).isEqualTo("No vino en una semana.");
        assertThat(release.get("claimId").asText()).isEqualTo("c-1");
        assertThat(release.get("actorId").asText()).isNotBlank();
        assertThat(body.get("events").get(0).get("reason").isNull()).isTrue();
        assertThat(result.getResponse().getContentAsString()).doesNotContain("@", "Es mío");
    }

    @Test
    void anObjectWithNoEventsHasAnEmptyHistoryAndAnUnknownOneIs404() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);

        var empty = mockMvc.perform(get("/api/lost-and-found/reception/items/it-1/history").with(reception())).andReturn();
        var unknown = mockMvc.perform(get("/api/lost-and-found/reception/items/nope/history").with(reception())).andReturn();

        assertThat(empty.getResponse().getStatus()).isEqualTo(200);
        assertThat(read(empty.getResponse().getContentAsString()).get("events")).isEmpty();
        assertThat(unknown.getResponse().getStatus()).isEqualTo(404);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_ADMIN", "ROLE_GUEST"})
    void onlyReceptionReadsTheHistory(String role) throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        assertThat(mockMvc.perform(get("/api/lost-and-found/reception/items/it-1/history").with(caller(ANA, role)))
                .andReturn().getResponse().getStatus()).isEqualTo(403);
    }
}
