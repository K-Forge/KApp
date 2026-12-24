package co.edu.konradlorenz.kapp.map;

import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.BuildingRepository;
import co.edu.konradlorenz.kapp.map.domain.Floor;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceRepository;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.http.MediaType;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * A stair, lift or ramp is one thing on every floor it reaches, tied by its {@code verticalCode}
 * (#213): where the code may be written, that a floor holds each code once, and the read that
 * groups a building's cores.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@TestPropertySource(properties = {
        // The placeholder campus is these tests' fixture; SurveyedCampusTest covers the survey.
        "kapp.map.survey-seed=false"
})
class VerticalCoreTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private BuildingRepository buildings;

    @Autowired
    private SpaceRepository spaces;

    private static RequestPostProcessor admin() {
        return jwt()
                .jwt(b -> b.subject("vertical-admin").claim("roles", List.of("ROLE_ADMIN")))
                .authorities(new SimpleGrantedAuthority("ROLE_ADMIN"));
    }

    private static RequestPostProcessor guest() {
        return jwt()
                .jwt(b -> b.subject("vertical-guest").claim("roles", List.of("ROLE_GUEST")))
                .authorities(new SimpleGrantedAuthority("ROLE_GUEST"));
    }

    /** The body of a space at (x, 0), 40 units across, so two of them on a floor never overlap. */
    private static String space(String building, String code, String type, int x, String verticalCode) {
        return """
                {
                  "code": "%s",
                  "name": "Fixture %s",
                  "typeCode": "%s",
                  "buildingCode": "%s",
                  "floorCode": "P1",
                  "shape": [{"x": %d, "y": 0}, {"x": %d, "y": 0}, {"x": %d, "y": 40}, {"x": %d, "y": 40}],
                  "verticalCode": "%s"
                }
                """.formatted(code, code, type, building, x, x + 40, x + 40, x, verticalCode);
    }

    private static String layoutWithTwoOfTheSame() {
        return """
                {
                  "version": 0,
                  "width": 400, "height": 400,
                  "spaces": [
                    {"code": "ESC-1", "name": "Escalera 1", "typeCode": "STAIRS", "verticalCode": "NORTE",
                     "shape": [{"x": 0, "y": 0}, {"x": 40, "y": 0}, {"x": 40, "y": 40}, {"x": 0, "y": 40}]},
                    {"code": "ESC-2", "name": "Escalera 2", "typeCode": "STAIRS", "verticalCode": "norte",
                     "shape": [{"x": 100, "y": 0}, {"x": 140, "y": 0}, {"x": 140, "y": 40}, {"x": 100, "y": 40}]}
                  ]
                }
                """;
    }

    private SpaceDocument stop(BuildingDocument building, String code, String floorCode, String verticalCode) {
        Instant now = Instant.now();
        Floor floor = building.floor(floorCode).orElseThrow();
        return new SpaceDocument(UUID.randomUUID().toString(), code, code, code, null, "Fixture " + code,
                "STAIRS", building.id(), building.code(), building.campus(), floorCode, floor.level(),
                List.of(), MapFixtures.square(0, 0, 40), List.of(), null, null, null, null, false, now, now,
                verticalCode);
    }

    @Test
    @DisplayName("a stair can carry a verticalCode, and the space reads it back")
    void aStairCarriesACode() throws Exception {
        buildings.save(MapFixtures.building("VC1"));

        mockMvc.perform(post("/api/map/spaces").with(admin()).contentType(MediaType.APPLICATION_JSON)
                        .content(space("VC1", "VC1-ESC", "STAIRS", 0, "VC1-NORTE")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.verticalCode").value("VC1-NORTE"));

        mockMvc.perform(get("/api/map/spaces/VC1-ESC").with(guest()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.verticalCode").value("VC1-NORTE"));
        assertThat(spaces.findByBuildingId(buildings.findByCode("VC1").orElseThrow().id()))
                .extracting(SpaceDocument::verticalCode).containsExactly("VC1-NORTE");
    }

    @Test
    @DisplayName("an office with a verticalCode is refused with 400: only circulation types carry one")
    void anOfficeCannotCarryACode() throws Exception {
        buildings.save(MapFixtures.building("VC2"));

        mockMvc.perform(post("/api/map/spaces").with(admin()).contentType(MediaType.APPLICATION_JSON)
                        .content(space("VC2", "VC2-OFI", "OFFICE", 0, "VC2-NORTE")))
                .andExpect(status().isBadRequest());

        assertThat(spaces.findByBuildingId(buildings.findByCode("VC2").orElseThrow().id()))
                .as("nothing was stored").isEmpty();
    }

    @Test
    @DisplayName("the same verticalCode on two spaces of one floor is refused with 409")
    void theSameCodeTwiceOnAFloorIsConflict() throws Exception {
        buildings.save(MapFixtures.building("VC3"));

        mockMvc.perform(post("/api/map/spaces").with(admin()).contentType(MediaType.APPLICATION_JSON)
                        .content(space("VC3", "VC3-A", "STAIRS", 0, "VC3-NORTE")))
                .andExpect(status().isCreated());
        mockMvc.perform(post("/api/map/spaces").with(admin()).contentType(MediaType.APPLICATION_JSON)
                        .content(space("VC3", "VC3-B", "STAIRS", 100, "vc3-norte")))
                .andExpect(status().isConflict());

        assertThat(spaces.findByBuildingId(buildings.findByCode("VC3").orElseThrow().id()))
                .as("the second was not stored").hasSize(1);
    }

    @Test
    @DisplayName("a layout save with the same verticalCode twice is refused with 400")
    void aLayoutWithTheSameCodeTwiceIsBadRequest() throws Exception {
        buildings.save(MapFixtures.building("VC4"));

        mockMvc.perform(put("/api/map/buildings/VC4/floors/P1/layout").with(admin())
                        .contentType(MediaType.APPLICATION_JSON).content(layoutWithTwoOfTheSame()))
                .andExpect(status().isBadRequest());

        assertThat(spaces.findByBuildingId(buildings.findByCode("VC4").orElseThrow().id()))
                .as("the layout was not saved").isEmpty();
    }

    @Test
    @DisplayName("vertical-cores groups each core with its floors, lowest first, ignoring the code's case")
    void coresAreGroupedLowestFloorFirst() throws Exception {
        BuildingDocument building = buildings.save(MapFixtures.building("VC5", List.of(),
                MapFixtures.floor("P1", 1), MapFixtures.floor("P2", 2), MapFixtures.floor("P3", 3)));
        spaces.save(stop(building, "VC5-3", "P3", "NORTE"));
        spaces.save(stop(building, "VC5-1", "P1", "NORTE"));
        spaces.save(stop(building, "VC5-2", "P2", "norte"));
        spaces.save(stop(building, "VC5-S1", "P1", "SUR"));
        spaces.save(stop(building, "VC5-UNTIED", "P2", null));

        mockMvc.perform(get("/api/map/buildings/VC5/vertical-cores").with(guest()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].verticalCode").value("NORTE"))
                .andExpect(jsonPath("$[0].typeCode").value("STAIRS"))
                .andExpect(jsonPath("$[0].floors.length()").value(3))
                .andExpect(jsonPath("$[0].floors[0].floorCode").value("P1"))
                .andExpect(jsonPath("$[0].floors[1].floorCode").value("P2"))
                .andExpect(jsonPath("$[0].floors[2].floorCode").value("P3"))
                .andExpect(jsonPath("$[1].verticalCode").value("SUR"))
                .andExpect(jsonPath("$[1].floors.length()").value(1));
    }

    @Test
    @DisplayName("vertical-cores is empty for a building whose spaces tie to nothing")
    void noCoresIsAnEmptyList() throws Exception {
        BuildingDocument building = buildings.save(MapFixtures.building("VC6"));
        spaces.save(stop(building, "VC6-ESC", "P1", null));

        mockMvc.perform(get("/api/map/buildings/VC6/vertical-cores").with(guest()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    @DisplayName("vertical-cores of an unknown building is 404")
    void anUnknownBuildingIsNotFound() throws Exception {
        mockMvc.perform(get("/api/map/buildings/NOPE/vertical-cores").with(guest()))
                .andExpect(status().isNotFound());
    }
}
