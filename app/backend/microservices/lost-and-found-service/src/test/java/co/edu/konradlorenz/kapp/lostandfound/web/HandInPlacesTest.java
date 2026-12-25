package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeService;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** The place is the map's: confirmed, named, and checked before any code is spent. */
class HandInPlacesTest extends AbstractLostAndFoundTest {

    @Autowired
    CodeService codes;

    @BeforeEach
    void clean() {
        cleanData();
    }

    private MvcResult send(String code, String place) throws Exception {
        String body = "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"KEYS\","
                + "\"description\":\"Llavero azul con tres llaves.\",\"place\":" + place + ","
                + "\"foundAt\":\"" + Instant.now().minus(1, ChronoUnit.HOURS) + "\"}";
        return mockMvc.perform(post("/api/lost-and-found/items").contentType(MediaType.APPLICATION_JSON)
                .content(body).with(student(ANA))).andReturn();
    }

    private String code() {
        return codes.issue(CodeKind.HAND_IN, null, DESK).code();
    }

    @Test
    void theAnswerAndBothListsCarryTheNamesTheMapGave() throws Exception {
        MvcResult created = send(code(), "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\",\"spaceCode\":\"201\"}");

        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        JsonNode place = read(created.getResponse().getContentAsString()).get("place");
        assertThat(place.get("buildingName").asText()).isEqualTo("Edificio Central");
        assertThat(place.get("floorName").asText()).isEqualTo("Piso 2");
        assertThat(place.get("spaceName").asText()).isEqualTo("Aula 201");

        for (String url : new String[]{"/api/lost-and-found/items", "/api/lost-and-found/me/handed-in"}) {
            String list = mockMvc.perform(get(url).with(student(ANA))).andReturn().getResponse().getContentAsString();
            assertThat(read(list).get("items").get(0).get("place").get("buildingName").asText()).isEqualTo("Edificio Central");
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"../x", "EC/../x", "a/b", "EC%2F..", "EC x", "EC?x=1", "-EC"})
    void aCodeThatIsNotTheMapsKindIs400AndTheMapIsNeverAsked(String bad) throws Exception {
        String code = code();
        String quoted = "\"" + bad + "\"";
        for (String place : new String[]{
                "{\"buildingCode\":" + quoted + "}",
                "{\"buildingCode\":\"EC\",\"floorCode\":" + quoted + "}",
                "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\",\"spaceCode\":" + quoted + "}"}) {
            assertThat(send(code, place).getResponse().getStatus()).as(place).isEqualTo(400);
        }
        Mockito.verifyNoInteractions(mapClient);
        assertThat(mongoTemplate.getCollection("items").countDocuments()).isZero();
    }

    @Test
    void aPlaceTheMapDoesNotKnowIs400AndTheCodeStaysValidAndUncounted() throws Exception {
        String code = code();
        for (String place : new String[]{
                "{\"buildingCode\":\"XX\"}",
                "{\"buildingCode\":\"EC\",\"floorCode\":\"P9\"}",
                "{\"buildingCode\":\"EC\",\"floorCode\":\"P1\",\"spaceCode\":\"201\"}",
                "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\",\"spaceCode\":\"999\"}"}) {
            for (int i = 0; i < 2; i++) { // more than the five wrong codes, over the rounds
                assertThat(send(code, place).getResponse().getStatus()).as(place).isEqualTo(400);
            }
        }
        JsonNode body = read(send(code, "{\"buildingCode\":\"XX\"}").getResponse().getContentAsString());
        assertThat(body.get("details").get(0).get("field").asText()).isEqualTo("place.buildingCode");

        assertThat(mongoTemplate.getCollection("codeAttempts").countDocuments()).isZero();
        assertThat(mongoTemplate.getCollection("items").countDocuments()).isZero();
        assertThat(send(code, "{\"buildingCode\":\"EC\"}").getResponse().getStatus()).as("the code is still valid").isEqualTo(201);
    }

    @Test
    void aMapThatDoesNotAnswerIs503WithRetryAfterAndTheCodeIsNotSpent() throws Exception {
        String code = code();
        Mockito.doThrow(new IllegalStateException("map-service is down")).when(mapClient).building("EC");

        for (int i = 0; i < 7; i++) {
            MvcResult down = send(code, "{\"buildingCode\":\"EC\"}");
            assertThat(down.getResponse().getStatus()).isEqualTo(503);
            assertThat(down.getResponse().getHeader("Retry-After")).isNotBlank();
        }
        assertThat(mongoTemplate.getCollection("codeAttempts").countDocuments()).isZero();
        assertThat(mongoTemplate.getCollection("items").countDocuments()).isZero();

        theMapKnowsTheEdificioCentral();
        assertThat(send(code, "{\"buildingCode\":\"EC\"}").getResponse().getStatus()).isEqualTo(201);
    }
}
