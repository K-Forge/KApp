package co.edu.konradlorenz.kapp.map;

import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.BuildingRepository;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceRepository;
import co.edu.konradlorenz.kapp.map.migration.V020_SearchWords;
import co.edu.konradlorenz.kapp.map.service.SearchWords;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.bson.Document;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** The search as somebody types it (#555). Its words are invented, so no seeded space holds them. */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestPropertySource(properties = "kapp.map.survey-seed=false")
class SpaceSearchTypingTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private BuildingRepository buildings;

    @Autowired
    private SpaceRepository spaces;

    @Autowired
    private MongoTemplate mongo;

    private BuildingDocument building;

    @BeforeAll
    void seed() {
        building = buildings.save(MapFixtures.building("TYPE"));
        space("T1", "803-S", "Laboratorio de Astronomía");
        space("T2", "805", "Aula Zafiro");
        space("T3", null, "Depósito Cuarzo");
        space("GEN-KRIPTON", null, "Oficina Ambar");
    }

    @ParameterizedTest(name = "{0}")
    @ValueSource(strings = {"astrono", "ASTRONOMIA", "Astronomía", "lab astro", "803", "803-S", "803s",
            "laboratorios astronomía", "sala de astronomía"})
    void findsAHalfWrittenName(String q) throws Exception {
        assertThat(search(q)).startsWith("T1");
    }

    @Test
    @DisplayName("a word the space lacks does not hide it when no space holds them all")
    void fallsBackToOneWord() throws Exception {
        assertThat(search("salón 805")).startsWith("T2");
    }

    @Test
    @DisplayName("when some space holds every word, the ones that hold only one are left out")
    void everyWordFirst() throws Exception {
        assertThat(search("aula zafir")).containsExactly("T2");
    }

    @ParameterizedTest(name = "{0}")
    @ValueSource(strings = {"stronom", "kripton", "GEN-KRIPTON", ".*", "((", "[0-9", "a-zz9-qq", "\\E.*"})
    void findsNothing(String q) throws Exception {
        assertThat(search(q)).doesNotContain("T1", "T2", "T3", "GEN-KRIPTON");
    }

    @Test
    @DisplayName("pages repeat and lose nothing under either rule")
    void pagesAreStable() throws Exception {
        for (String q : List.of("cuarz", "cuarzo inexistente")) {
            assertThat(search(q)).containsExactly("T3");
        }
        List<String> whole = search("zafiro astronomia cuarzo");
        List<String> walked = new ArrayList<>();
        for (int page = 0; page < whole.size(); page++) {
            walked.addAll(search("zafiro astronomia cuarzo", page, 1));
        }
        assertThat(walked).containsExactlyElementsOf(whole).containsExactly("T1", "T2", "T3");
    }

    @Test
    @DisplayName("an edited space is found by its new name, and the words are in no answer")
    void followsAnEdit() throws Exception {
        SpaceDocument added = space("T4", "807", "Sala Onix");
        spaces.save(named(added, "Sala Topacio"));

        assertThat(search("topac")).containsExactly("T4");
        assertThat(search("onix")).isEmpty();
        assertThat(body("topac", 0, 20)).doesNotContain(SearchWords.FIELD);
    }

    @Test
    @DisplayName("the migration gives a stored space its words back and leaves the rest of it alone")
    void backfills() throws Exception {
        Document filter = new Document("buildingCode", "TYPE").append("code", "T3");
        mongo.getCollection("spaces").updateOne(filter,
                new Document("$unset", new Document(SearchWords.FIELD, "")));
        assertThat(search("cuarzo")).isEmpty();
        Object updatedAt = mongo.getCollection("spaces").find(filter).first().get("updatedAt");

        new V020_SearchWords().execute(mongo);

        assertThat(search("cuarzo")).containsExactly("T3");
        assertThat(mongo.getCollection("spaces").find(filter).first().get("updatedAt")).isEqualTo(updatedAt);
    }

    private SpaceDocument space(String code, String doorCode, String name) {
        SpaceDocument fixture = MapFixtures.space(building, code, "P1", 40, 40);
        return spaces.save(new SpaceDocument(fixture.id(), code, doorCode, doorCode, null, name, "OTHER",
                fixture.buildingId(), fixture.buildingCode(), fixture.campus(), fixture.floorCode(),
                fixture.floorLevel(), List.of(), fixture.shape(), fixture.doors(), null, null, null, null, false,
                fixture.createdAt(), fixture.updatedAt()));
    }

    private static SpaceDocument named(SpaceDocument s, String name) {
        return new SpaceDocument(s.id(), s.code(), s.doorCode(), s.baseCode(), s.wing(), name, s.typeCode(),
                s.buildingId(), s.buildingCode(), s.campus(), s.floorCode(), s.floorLevel(), s.aliases(), s.shape(),
                s.doors(), null, null, null, null, false, s.createdAt(), s.updatedAt());
    }

    private List<String> search(String q) throws Exception {
        return search(q, 0, 20);
    }

    private List<String> search(String q, int page, int size) throws Exception {
        List<String> codes = new ArrayList<>();
        new ObjectMapper().readTree(body(q, page, size)).get("content")
                .forEach((JsonNode item) -> codes.add(item.get("code").asText()));
        return codes;
    }

    private String body(String q, int page, int size) throws Exception {
        return mockMvc.perform(get("/api/map/spaces/search").param("q", q).param("buildingCode", "TYPE")
                        .param("page", String.valueOf(page)).param("size", String.valueOf(size))
                        .with(jwt().jwt(b -> b.subject("typing").claim("roles", List.of("ROLE_GUEST")))
                                .authorities(new SimpleGrantedAuthority("ROLE_GUEST"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
    }
}
