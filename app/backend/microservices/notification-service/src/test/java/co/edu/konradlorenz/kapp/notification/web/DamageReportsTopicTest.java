package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** The damage-reports topic of the real catalog: its types and its place in the settings. */
class DamageReportsTopicTest extends AbstractNotificationTest {

    @ParameterizedTest
    @ValueSource(strings = {"REPORT_VALIDATED", "REPORT_STARTED", "REPORT_RESOLVED", "REPORT_DISMISSED"})
    @DisplayName("each damage-reports type is accepted and belongs to DAMAGE_REPORTS")
    void typesBelongToTheTopic(String type) throws Exception {
        String body = """
                {"idempotencyKey": "dr-%s", "userId": "%s", "type": "%s", "title": "Tu reporte fue validado",
                 "body": "Luces en Edificio Central.", "target": {"kind": "REPORT", "id": "abc"}}"""
                .formatted(type, ANA, type);
        mockMvc.perform(post("/internal/notifications").header("X-Internal-Token", INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.topic").value("DAMAGE_REPORTS"))
                .andExpect(jsonPath("$.target.kind").value("REPORT"));
    }

    @Test
    @DisplayName("the topic is listed after the lost objects, on and not locked")
    void listedAndNotLocked() throws Exception {
        mockMvc.perform(get("/api/notifications/me/preferences").with(student(ANA)))
                .andExpect(jsonPath("$.topics[2].topic").value("DAMAGE_REPORTS"))
                .andExpect(jsonPath("$.topics[2].push").value(true))
                .andExpect(jsonPath("$.topics[2].locked").value(false));
    }
}
