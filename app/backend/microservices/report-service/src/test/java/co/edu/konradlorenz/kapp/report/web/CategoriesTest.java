package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class CategoriesTest extends AbstractReportTest {

    private static final String PATH = "/api/damage-reports/categories";

    @Test
    void listsTheTenCategoriesOfTheContract() throws Exception {
        String body = mockMvc.perform(get(PATH).with(student(ANA)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        JsonNode items = read(body).get("items");
        assertThat(items).hasSize(10);
        assertThat(items.get(0).get("code").asText()).isEqualTo("LIGHTING");
        assertThat(items.get(0).get("name").asText()).isEqualTo("Iluminación");
        assertThat(items.get(0).has("photoAllowed")).as("no photo in 1.0.0").isFalse();
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_MAINTENANCE"})
    void membersAndMaintenanceMayRead(String role) throws Exception {
        mockMvc.perform(get(PATH).with(caller(ANA, role))).andExpect(status().isOk());
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_UNASSIGNED", "ROLE_GUEST", "ROLE_ADMIN"})
    void aPersonTheUniversityDoesNotKnowIsRefused(String role) throws Exception {
        mockMvc.perform(get(PATH).with(caller(ANA, role))).andExpect(status().isForbidden());
    }

    @Test
    void noTokenIsUnauthorized() throws Exception {
        mockMvc.perform(get(PATH)).andExpect(status().isUnauthorized());
    }
}
