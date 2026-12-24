package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** The inbox as the contract pages it: newest first, by an opaque cursor that survives new arrivals. */
class InboxPagingTest extends AbstractNotificationTest {

    private JsonNode page(String userId, String query) throws Exception {
        String body = mockMvc.perform(get("/api/notifications/me" + query).with(student(userId)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return read(body);
    }

    private static List<String> ids(JsonNode page) {
        List<String> ids = new ArrayList<>();
        page.get("items").forEach(n -> ids.add(n.get("id").asText()));
        return ids;
    }

    @Test
    @DisplayName("an empty inbox is 200 with no items, no cursor and nothing unread")
    void emptyInbox() throws Exception {
        mockMvc.perform(get("/api/notifications/me").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items", hasSize(0)))
                .andExpect(jsonPath("$.nextCursor").value((Object) null))
                .andExpect(jsonPath("$.unreadCount").value(0));
    }

    @Test
    @DisplayName("paging while notices arrive skips none and repeats none, and the new ones show on the first page")
    void pagingWhileNoticesArrive() throws Exception {
        Instant base = Instant.now().minus(2, ChronoUnit.HOURS);
        List<String> expected = new ArrayList<>();
        for (int i = 0; i < 7; i++) {
            // n0 is the oldest, n6 the newest.
            seed("old-" + i, ANA, base.plus(i, ChronoUnit.MINUTES), false);
        }
        for (int i = 6; i >= 0; i--) {
            expected.add("old-" + i);
        }

        JsonNode first = page(ANA, "?limit=3");
        assertThat(ids(first)).isEqualTo(expected.subList(0, 3));
        assertThat(first.get("unreadCount").asInt()).isEqualTo(7);

        // Two notices arrive through the internal endpoint while the reader is on page one.
        for (int i = 0; i < 2; i++) {
            mockMvc.perform(post("/internal/notifications")
                            .header("X-Internal-Token", INTERNAL_TOKEN)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    {"idempotencyKey": "arrives-%d", "userId": "%s", "type": "ROLE_CHANGED",
                                     "title": "Tu rol cambió", "body": "Un administrador te asignó un rol.",
                                     "target": {"kind": "PROFILE", "id": null}}""".formatted(i, ANA)))
                    .andExpect(status().isCreated());
        }

        JsonNode second = page(ANA, "?limit=3&cursor=" + first.get("nextCursor").asText());
        assertThat(ids(second)).isEqualTo(expected.subList(3, 6));
        // The count is the person's, so it already includes what arrived.
        assertThat(second.get("unreadCount").asInt()).isEqualTo(9);

        JsonNode third = page(ANA, "?limit=3&cursor=" + second.get("nextCursor").asText());
        assertThat(ids(third)).isEqualTo(expected.subList(6, 7));
        assertThat(third.get("nextCursor").isNull()).isTrue();

        // Reading the first page again is what shows the two new notices, on top.
        JsonNode refreshed = page(ANA, "?limit=3");
        assertThat(refreshed.get("items").get(0).get("createdAt").asText())
                .isGreaterThan(first.get("items").get(0).get("createdAt").asText());
        List<String> top = ids(refreshed);
        assertThat(top.subList(0, 2)).doesNotContainAnyElementsOf(expected);
        assertThat(top.get(2)).isEqualTo("old-6");
    }

    @Test
    @DisplayName("notices created at the same millisecond are ordered by id and none is lost between pages")
    void tieOnCreatedAt() throws Exception {
        Instant same = Instant.now().minus(1, ChronoUnit.HOURS);
        for (int i = 1; i <= 5; i++) {
            seed("tie-" + i, ANA, same, false);
        }

        List<String> seen = new ArrayList<>();
        String cursor = null;
        int pages = 0;
        do {
            JsonNode page = page(ANA, "?limit=2" + (cursor == null ? "" : "&cursor=" + cursor));
            seen.addAll(ids(page));
            cursor = page.get("nextCursor").isNull() ? null : page.get("nextCursor").asText();
            pages++;
        } while (cursor != null);

        assertThat(pages).isEqualTo(3);
        assertThat(seen).containsExactly("tie-5", "tie-4", "tie-3", "tie-2", "tie-1");
    }

    @Test
    @DisplayName("a cursor is bound to its filter: one issued for all notices is refused with unreadOnly, and the reverse")
    void cursorOfAnotherFilter() throws Exception {
        Instant base = Instant.now().minus(1, ChronoUnit.HOURS);
        for (int i = 0; i < 3; i++) {
            seed("f-" + i, ANA, base.plus(i, ChronoUnit.MINUTES), false);
        }
        String all = page(ANA, "?limit=1").get("nextCursor").asText();
        String unread = page(ANA, "?limit=1&unreadOnly=true").get("nextCursor").asText();

        mockMvc.perform(get("/api/notifications/me?limit=1&unreadOnly=true&cursor=" + all).with(student(ANA)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("cursor"));
        mockMvc.perform(get("/api/notifications/me?limit=1&cursor=" + unread).with(student(ANA)))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("a cursor that does not decode, or is older than a notice can be, is 400")
    void invalidCursors() throws Exception {
        seed("c-1", ANA, Instant.now().minus(1, ChronoUnit.HOURS), false);
        mockMvc.perform(get("/api/notifications/me?cursor=not-a-cursor").with(student(ANA)))
                .andExpect(status().isBadRequest());

        long ancient = Instant.now().minus(200, ChronoUnit.DAYS).toEpochMilli();
        String tooOld = Base64.getUrlEncoder().withoutPadding().encodeToString(
                ("{\"t\":" + ancient + ",\"i\":\"c-0\",\"u\":false}").getBytes(StandardCharsets.UTF_8));
        mockMvc.perform(get("/api/notifications/me?cursor=" + tooOld).with(student(ANA)))
                .andExpect(status().isBadRequest());
    }

    @Test
    @DisplayName("a limit outside 1 to 50 is 400")
    void limitBounds() throws Exception {
        for (String limit : List.of("0", "51", "-3")) {
            mockMvc.perform(get("/api/notifications/me?limit=" + limit).with(student(ANA)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.details[0].field").value("limit"));
        }
    }

    @Test
    @DisplayName("unreadOnly keeps the unread ones, and unreadCount still counts every unread notice")
    void unreadOnly() throws Exception {
        Instant base = Instant.now().minus(1, ChronoUnit.HOURS);
        seed("u-0", ANA, base, true);
        seed("u-1", ANA, base.plus(1, ChronoUnit.MINUTES), false);
        seed("u-2", ANA, base.plus(2, ChronoUnit.MINUTES), false);

        JsonNode unread = page(ANA, "?limit=1&unreadOnly=true");
        assertThat(ids(unread)).containsExactly("u-2");
        assertThat(unread.get("unreadCount").asInt()).isEqualTo(2);
        assertThat(ids(page(ANA, "?unreadOnly=true&limit=10"))).containsExactly("u-2", "u-1");
        assertThat(ids(page(ANA, ""))).containsExactly("u-2", "u-1", "u-0");
    }

    @Test
    @DisplayName("a notification past its expiresAt is hidden even before the TTL deletes it")
    void expiredIsHidden() throws Exception {
        Instant long_ago = Instant.now().minus(100, ChronoUnit.DAYS);
        mongoTemplate.insert(new StoredNotification("expired", ANA, "k-expired", "ROLE_CHANGED",
                "ACCOUNT", "t", "b", "PROFILE", null, false, null,
                long_ago.truncatedTo(ChronoUnit.MILLIS),
                Instant.now().minus(10, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MILLIS)));
        seed("alive", ANA, Instant.now().minus(1, ChronoUnit.HOURS), false);

        JsonNode page = page(ANA, "");
        assertThat(ids(page)).containsExactly("alive");
        assertThat(page.get("unreadCount").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName("each notification carries its target, read state and dates as the contract says")
    void shape() throws Exception {
        seed("shape-1", ANA, Instant.now().minus(1, ChronoUnit.HOURS), false);
        mockMvc.perform(get("/api/notifications/me").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].id").value("shape-1"))
                .andExpect(jsonPath("$.items[0].type").value("ROLE_CHANGED"))
                .andExpect(jsonPath("$.items[0].topic").value("ACCOUNT"))
                .andExpect(jsonPath("$.items[0].target.kind").value("PROFILE"))
                .andExpect(jsonPath("$.items[0].target.id").value((Object) null))
                .andExpect(jsonPath("$.items[0].read").value(false))
                .andExpect(jsonPath("$.items[0].readAt").value((Object) null))
                .andExpect(jsonPath("$.items[0].createdAt").exists())
                .andExpect(jsonPath("$.items[0].expiresAt").exists());
    }
}
