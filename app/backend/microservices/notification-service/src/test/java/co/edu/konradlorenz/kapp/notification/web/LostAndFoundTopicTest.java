package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** The lost-objects topic of the real catalog: its types, its targets, and a silenced push that keeps the inbox. */
class LostAndFoundTopicTest extends AbstractNotificationTest {

    private static String body(String key, String userId, String type, String kind) {
        return """
                {"idempotencyKey": "%s", "userId": "%s", "type": "%s", "title": "Tu reclamo fue confirmado",
                 "body": "Abre la aplicación para ver el estado.", "target": {"kind": "%s", "id": "abc"}}"""
                .formatted(key, userId, type, kind);
    }

    @ParameterizedTest
    @ValueSource(strings = {"CLAIM_CONFIRMED", "CLAIM_REJECTED", "CLAIM_CANCELLED", "HANDED_IN_DELIVERED"})
    @DisplayName("each lost-objects type is accepted and belongs to LOST_AND_FOUND")
    void typesBelongToTheTopic(String type) throws Exception {
        String kind = type.equals("HANDED_IN_DELIVERED") ? "HANDED_IN_ITEM" : "CLAIM";
        mockMvc.perform(post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content(body("lf-" + type, ANA, type, kind)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.topic").value("LOST_AND_FOUND"))
                .andExpect(jsonPath("$.target.kind").value(kind))
                .andExpect(jsonPath("$.target.id").value("abc"));
    }

    @Test
    @DisplayName("the topic is listed after ACCOUNT, on and not locked; silencing its push leaves the notice in the inbox")
    void silencingThePushKeepsTheInbox() throws Exception {
        mockMvc.perform(post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content(body("lf-silent", ANA, "CLAIM_CONFIRMED", "CLAIM")))
                .andExpect(status().isCreated());

        mockMvc.perform(get("/api/notifications/me/preferences").with(student(ANA)))
                .andExpect(jsonPath("$.topics[1].topic").value("LOST_AND_FOUND"))
                .andExpect(jsonPath("$.topics[1].push").value(true))
                .andExpect(jsonPath("$.topics[1].locked").value(false));
        mockMvc.perform(put("/api/notifications/me/preferences/LOST_AND_FOUND").with(student(ANA))
                        .contentType(MediaType.APPLICATION_JSON).content("{\"push\": false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.push").value(false));

        mockMvc.perform(get("/api/notifications/me").with(student(ANA)))
                .andExpect(jsonPath("$.items[0].type").value("CLAIM_CONFIRMED"))
                .andExpect(jsonPath("$.unreadCount").value(1));
    }
}
