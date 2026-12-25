package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class CategoriesTest extends AbstractLostAndFoundTest {

    private static final String PATH = "/api/lost-and-found/categories";

    @Test
    void listsTheElevenCategoriesAndNeverAllowsAPhotoOfAnIdentityDocument() throws Exception {
        String body = mockMvc.perform(get(PATH).with(student(ANA)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        JsonNode items = read(body).get("items");
        assertThat(items).hasSize(11);
        for (JsonNode item : items) {
            boolean identity = item.get("code").asText().matches("DOCUMENT|ID_CARD|BANK_CARD");
            assertThat(item.get("photoAllowed").asBoolean()).as(item.get("code").asText()).isEqualTo(!identity);
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_RECEPTION"})
    void membersAndReceptionMayRead(String role) throws Exception {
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
