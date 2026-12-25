package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeGenerator;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Duration;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class HandInCodesTest extends AbstractLostAndFoundTest {

    private static final String PATH = "/api/lost-and-found/reception/handin-codes";

    @BeforeEach
    void clean() {
        mongoTemplate.getCollection("codes").deleteMany(new Document());
    }

    private JsonNode issue() throws Exception {
        return read(mockMvc.perform(post(PATH).with(reception()))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString());
    }

    @Test
    void receptionGetsAnEightCharacterCodeThatLastsFifteenMinutes() throws Exception {
        Instant before = Instant.now();
        JsonNode body = issue();

        assertThat(body.get("code").asText()).hasSize(8).matches("[" + CodeGenerator.ALPHABET + "]{8}");
        Instant expires = Instant.parse(body.get("expiresAt").asText());
        assertThat(Duration.between(before, expires)).isBetween(Duration.ofMinutes(14), Duration.ofMinutes(16));
    }

    @Test
    void theCodeIsStoredOnlyAsAKeyedHash() throws Exception {
        String code = issue().get("code").asText();

        Document stored = mongoTemplate.getCollection("codes").find().first();
        assertThat(stored).isNotNull();
        assertThat(stored.toJson()).doesNotContain(code);
        assertThat(stored.getString("hash")).hasSize(64);
        assertThat(stored.getString("kind")).isEqualTo("HAND_IN");
        assertThat(stored.get("usedAt")).isNull();
    }

    @Test
    void everyCodeIsDifferent() throws Exception {
        assertThat(issue().get("code").asText()).isNotEqualTo(issue().get("code").asText());
        assertThat(mongoTemplate.getCollection("codes").countDocuments()).isEqualTo(2);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_ADMIN", "ROLE_UNASSIGNED", "ROLE_GUEST"})
    void onlyReceptionMayIssueOne(String role) throws Exception {
        mockMvc.perform(post(PATH).with(caller(ANA, role))).andExpect(status().isForbidden());
        assertThat(mongoTemplate.getCollection("codes").countDocuments()).isZero();
    }

    @Test
    void noTokenIsUnauthorized() throws Exception {
        mockMvc.perform(post(PATH)).andExpect(status().isUnauthorized());
    }

    @Test
    void theDatabaseExpiresCodesAndNeverHoldsTwoAlike() {
        var indexes = mongoTemplate.getCollection("codes").listIndexes().into(new java.util.ArrayList<>());
        assertThat(indexes).anySatisfy(i -> {
            assertThat(i.getString("name")).isEqualTo("ttl_codes_expires_at");
            assertThat(((Number) i.get("expireAfterSeconds")).longValue()).isZero();
        });
        assertThat(indexes).anySatisfy(i -> {
            assertThat(i.getString("name")).isEqualTo("uk_codes_kind_hash");
            assertThat(i.getBoolean("unique")).isTrue();
        });
    }
}
