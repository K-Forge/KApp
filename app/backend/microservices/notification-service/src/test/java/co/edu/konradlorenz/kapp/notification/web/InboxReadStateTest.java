package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Marking read, the count, and what nobody may touch: someone else's inbox. */
class InboxReadStateTest extends AbstractNotificationTest {

    private final Instant base = Instant.now().minus(1, ChronoUnit.HOURS);

    private StoredNotification stored(String id) {
        return mongoTemplate.findById(id, StoredNotification.class);
    }

    @Test
    @DisplayName("marking one read answers the new count, and repeating it keeps the first readAt")
    void markOneIsIdempotent() throws Exception {
        seed("m-1", ANA, base, false);
        seed("m-2", ANA, base.plus(1, ChronoUnit.MINUTES), false);

        mockMvc.perform(put("/api/notifications/me/items/m-1/read").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.unreadCount").value(1));
        Instant firstReadAt = stored("m-1").readAt();
        assertThat(stored("m-1").read()).isTrue();
        assertThat(firstReadAt).isNotNull();

        mockMvc.perform(put("/api/notifications/me/items/m-1/read").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.unreadCount").value(1));
        assertThat(stored("m-1").readAt()).isEqualTo(firstReadAt);
    }

    @Test
    @DisplayName("someone else's notification is 404, the same as one that does not exist, and stays unread")
    void foreignIdIs404() throws Exception {
        seed("ana-only", ANA, base, false);

        mockMvc.perform(put("/api/notifications/me/items/ana-only/read").with(student(LUIS)))
                .andExpect(status().isNotFound());
        mockMvc.perform(put("/api/notifications/me/items/does-not-exist/read").with(student(LUIS)))
                .andExpect(status().isNotFound());
        assertThat(stored("ana-only").read()).isFalse();
    }

    @Test
    @DisplayName("an expired notification cannot be marked: it is 404")
    void expiredIs404() throws Exception {
        mongoTemplate.insert(new StoredNotification("gone", ANA, "k-gone", "ROLE_CHANGED", "ACCOUNT",
                "t", "b", "PROFILE", null, false, null, base.truncatedTo(ChronoUnit.MILLIS),
                Instant.now().minus(1, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MILLIS)));
        mockMvc.perform(put("/api/notifications/me/items/gone/read").with(student(ANA)))
                .andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("read-all with no body marks every unread notice of the caller and nobody else's")
    void readAllWithNoBody() throws Exception {
        seed("a-1", ANA, base, false);
        seed("a-2", ANA, base.plus(1, ChronoUnit.MINUTES), false);
        seed("l-1", LUIS, base, false);

        mockMvc.perform(post("/api/notifications/me/read-all").with(student(ANA)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(2))
                .andExpect(jsonPath("$.unreadCount").value(0));
        assertThat(stored("l-1").read()).isFalse();

        mockMvc.perform(post("/api/notifications/me/read-all").with(student(ANA)))
                .andExpect(jsonPath("$.updated").value(0));
    }

    @Test
    @DisplayName("read-all with upTo leaves unread what is newer than the instant the client drew")
    void readAllUpTo() throws Exception {
        Instant seenNewest = base.plus(1, ChronoUnit.MINUTES).truncatedTo(ChronoUnit.MILLIS);
        seed("s-1", ANA, base, false);
        seed("s-2", ANA, seenNewest, false);
        seed("s-3", ANA, base.plus(5, ChronoUnit.MINUTES), false);

        mockMvc.perform(post("/api/notifications/me/read-all").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"upTo\": \"" + seenNewest + "\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(2))
                .andExpect(jsonPath("$.unreadCount").value(1));
        assertThat(stored("s-2").read()).isTrue();
        assertThat(stored("s-3").read()).isFalse();
    }

    @Test
    @DisplayName("an upTo in the future counts as now: it marks what exists and nothing more")
    void readAllUpToInTheFuture() throws Exception {
        seed("fut-1", ANA, base, false);
        mockMvc.perform(post("/api/notifications/me/read-all").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"upTo\": \"2999-01-01T00:00:00Z\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(1));
    }

    @Test
    @DisplayName("the unread count is the caller's alone")
    void unreadCountIsPerCaller() throws Exception {
        seed("c-a", ANA, base, false);
        seed("c-l1", LUIS, base, false);
        seed("c-l2", LUIS, base.plus(1, ChronoUnit.MINUTES), false);
        mockMvc.perform(get("/api/notifications/me/unread-count").with(student(LUIS)))
                .andExpect(jsonPath("$.unreadCount").value(2));
        mockMvc.perform(get("/api/notifications/me/unread-count").with(student(ANA)))
                .andExpect(jsonPath("$.unreadCount").value(1));
    }

    @ParameterizedTest(name = "{0} has an inbox")
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_UNASSIGNED", "ROLE_ADMIN"})
    @DisplayName("every member, a profile role without one included, reads their inbox")
    void membersRead(String role) throws Exception {
        mockMvc.perform(get("/api/notifications/me").with(caller(ANA, role)))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("a visitor with a day pass is 403, and a request with no token is 401")
    void guestAndAnonymous() throws Exception {
        mockMvc.perform(get("/api/notifications/me").with(caller(ANA, "ROLE_GUEST")))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/notifications/me/unread-count").with(caller(ANA, "ROLE_GUEST")))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/notifications/me"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post("/api/notifications/me/read-all"))
                .andExpect(status().isUnauthorized());
    }
}
