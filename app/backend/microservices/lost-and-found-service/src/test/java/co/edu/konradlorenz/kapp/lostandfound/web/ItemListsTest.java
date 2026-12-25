package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class ItemListsTest extends AbstractLostAndFoundTest {

    private static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");
    private static final String SECRET_DESCRIPTION = "Llavero azul con un muñeco de goma";
    private static final String FINDER_EMAIL = "lucia.torres@konradlorenz.edu.co";

    @BeforeEach
    void clean() {
        cleanData();
    }

    private void seed(String id, String category, String building, ItemStatus status, String by, Instant handedInAt) {
        mongoTemplate.insert(new StoredItem(id, category, SECRET_DESCRIPTION, building, "Edificio", "P2", "Piso 2", null, null, handedInAt,
                "2026-12-19", status, by, FINDER_EMAIL, handedInAt));
    }

    private JsonNode page(String url, RequestPostProcessor who) throws Exception {
        return read(mockMvc.perform(get(url).with(who)).andExpect(status().isOk()).andReturn().getResponse().getContentAsString());
    }

    private List<String> ids(JsonNode page) {
        List<String> ids = new ArrayList<>();
        page.get("items").forEach(i -> ids.add(i.get("id").asText()));
        return ids;
    }

    @Test
    void theStorageListHoldsOnlyWhatIsInStorageNewestFirstAndNothingMore() throws Exception {
        seed("a", "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0);
        seed("b", "BAG", "CPC1", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(60));
        seed("c", "KEYS", "EC", ItemStatus.RESERVED, LUIS, T0.plusSeconds(120));
        seed("d", "KEYS", "EC", ItemStatus.DELIVERED, LUIS, T0.plusSeconds(180));

        JsonNode current = page("/api/lost-and-found/items", student(ANA));

        assertThat(ids(current)).containsExactly("b", "a");
        assertThat(current.get("nextCursor").isNull()).isTrue();
        List<String> keys = new ArrayList<>();
        current.get("items").get(0).fieldNames().forEachRemaining(keys::add);
        assertThat(keys).containsExactlyInAnyOrder("id", "categoryCode", "categoryName", "place", "foundOn");
    }

    @Test
    void theStorageListNeverCarriesTheDescriptionAnE_mailOrWhoHandedItIn() throws Exception {
        seed("a", "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0);

        String body = mockMvc.perform(get("/api/lost-and-found/items").with(student(ANA)))
                .andReturn().getResponse().getContentAsString();

        assertThat(body).doesNotContain(SECRET_DESCRIPTION, "Llavero", FINDER_EMAIL, "@", "handedIn", LUIS, "description");
    }

    @Test
    void pagesCoverEverythingOnceEvenWithTheSameInstant() throws Exception {
        Set<String> expected = new HashSet<>();
        for (int i = 0; i < 7; i++) { // the first four share one instant
            String id = "item-" + i;
            expected.add(id);
            seed(id, "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, i < 4 ? T0 : T0.plusSeconds(i));
        }

        List<String> seen = new ArrayList<>();
        String cursor = null;
        int pages = 0;
        do {
            JsonNode current = page("/api/lost-and-found/items?limit=3" + (cursor == null ? "" : "&cursor=" + cursor), student(ANA));
            seen.addAll(ids(current));
            cursor = current.get("nextCursor").isNull() ? null : current.get("nextCursor").asText();
            pages++;
        } while (cursor != null && pages < 10);

        assertThat(seen).hasSize(7).doesNotHaveDuplicates().containsExactlyInAnyOrderElementsOf(expected);
        assertThat(pages).isEqualTo(3);
    }

    @Test
    void anObjectThatArrivesBetweenPagesDoesNotShiftTheNextOne() throws Exception {
        for (int i = 0; i < 4; i++) {
            seed("item-" + i, "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(i));
        }
        JsonNode first = page("/api/lost-and-found/items?limit=2", student(ANA));
        seed("newest", "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(600));

        JsonNode second = page("/api/lost-and-found/items?limit=2&cursor=" + first.get("nextCursor").asText(), student(ANA));

        assertThat(ids(first)).containsExactly("item-3", "item-2");
        assertThat(ids(second)).containsExactly("item-1", "item-0");
    }

    @Test
    void filtersByCategoryAndBuilding() throws Exception {
        seed("a", "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0);
        seed("b", "BAG", "EC", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(1));
        seed("c", "KEYS", "CPC1", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(2));

        assertThat(ids(page("/api/lost-and-found/items?categoryCode=KEYS", student(ANA)))).containsExactly("c", "a");
        assertThat(ids(page("/api/lost-and-found/items?buildingCode=EC", student(ANA)))).containsExactly("b", "a");
        assertThat(ids(page("/api/lost-and-found/items?categoryCode=KEYS&buildingCode=EC", student(ANA)))).containsExactly("a");
        assertThat(ids(page("/api/lost-and-found/items?categoryCode=NOPE", student(ANA)))).isEmpty();
    }

    @Test
    void aCursorIsTiedToItsFilterAndMustBeOneWeIssued() throws Exception {
        for (int i = 0; i < 4; i++) {
            seed("item-" + i, "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(i));
        }
        String cursor = page("/api/lost-and-found/items?limit=2", student(ANA)).get("nextCursor").asText();

        for (String url : List.of(
                "/api/lost-and-found/items?categoryCode=KEYS&cursor=" + cursor,
                "/api/lost-and-found/items?buildingCode=EC&cursor=" + cursor,
                "/api/lost-and-found/me/handed-in?cursor=" + cursor,
                "/api/lost-and-found/items?cursor=not-a-cursor",
                "/api/lost-and-found/items?limit=0",
                "/api/lost-and-found/items?limit=51")) {
            mockMvc.perform(get(url).with(student(ANA))).andExpect(status().isBadRequest());
        }
    }

    @Test
    void anEmptyListIs200WithNoCursor() throws Exception {
        JsonNode current = page("/api/lost-and-found/items", student(ANA));
        assertThat(current.get("items")).isEmpty();
        assertThat(current.get("nextCursor").isNull()).isTrue();
    }

    @Test
    void whatIHandedInIsOnlyMineWithWhereEachStandsAndNoDescription() throws Exception {
        seed("mine-1", "KEYS", "EC", ItemStatus.IN_STORAGE, ANA, T0);
        seed("mine-2", "BAG", "EC", ItemStatus.DELIVERED, ANA, T0.plusSeconds(10));
        seed("his", "KEYS", "EC", ItemStatus.IN_STORAGE, LUIS, T0.plusSeconds(20));

        JsonNode current = page("/api/lost-and-found/me/handed-in", student(ANA));

        assertThat(ids(current)).containsExactly("mine-2", "mine-1");
        assertThat(current.get("items").get(0).get("status").asText()).isEqualTo("DELIVERED");
        assertThat(current.toString()).doesNotContain(SECRET_DESCRIPTION, FINDER_EMAIL, "@", "description", "handedInBy");
        assertThat(ids(page("/api/lost-and-found/me/handed-in", student("nobody")))).isEmpty();
    }

    @ParameterizedTest
    @ValueSource(strings = {"/api/lost-and-found/items", "/api/lost-and-found/me/handed-in"})
    void onlyTheCommunityReadsTheLists(String url) throws Exception {
        for (String role : List.of("ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF")) {
            mockMvc.perform(get(url).with(caller(ANA, role))).andExpect(status().isOk());
        }
        for (String role : List.of("ROLE_RECEPTION", "ROLE_ADMIN", "ROLE_UNASSIGNED", "ROLE_GUEST")) {
            mockMvc.perform(get(url).with(caller(ANA, role))).andExpect(status().isForbidden());
        }
        mockMvc.perform(get(url)).andExpect(status().isUnauthorized());
    }
}
