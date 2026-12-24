package co.edu.konradlorenz.kapp.map;

import co.edu.konradlorenz.kapp.map.domain.Accessibility;
import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.BuildingRepository;
import co.edu.konradlorenz.kapp.map.domain.Floor;
import co.edu.konradlorenz.kapp.map.domain.FloorStatus;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceRepository;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.hamcrest.Matchers.hasSize;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * What the surveyed campus cannot show yet, with buildings built for the purpose: floors known to be step-free or
 * stairs-only, and the answer for a space of the invented placeholder campus ({@code BUILDING}).
 *
 * <p>{@code FX} has a lift and a stair on P1 and P2 and a stair alone up to a stairs-only P3. {@code FY} has a
 * stair alone between its two step-free floors.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestPropertySource(properties = "kapp.map.survey-seed=false")
class DirectionsFixtureTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private BuildingRepository buildings;

    @Autowired
    private SpaceRepository spaces;

    private static Floor floor(String code, double level, Accessibility accessibility) {
        return new Floor(code, level, code, FloorStatus.DRAFT, accessibility, null, 100, 100, List.of(), List.of(), 0);
    }

    private static SpaceDocument space(BuildingDocument building, String code, String floorCode, String typeCode,
                                       String verticalCode) {
        Floor floor = building.floor(floorCode).orElseThrow();
        Instant now = Instant.now();
        return new SpaceDocument(UUID.randomUUID().toString(), code, code, code, null, "Fixture " + code, typeCode,
                building.id(), building.code(), building.campus(), floorCode, floor.level(), List.of(), null, List.of(),
                null, null, null, null, false, now, now, verticalCode);
    }

    @BeforeAll
    void fixtures() {
        BuildingDocument fx = buildings.save(MapFixtures.building("FX", List.of(),
                floor("P1", 1, Accessibility.STEP_FREE), floor("P2", 2, Accessibility.STEP_FREE),
                floor("P3", 3, Accessibility.STAIRS_ONLY)));
        spaces.saveAll(List.of(
                space(fx, "P1-L", "P1", "ELEVATOR", "FX-L"), space(fx, "P2-L", "P2", "ELEVATOR", "FX-L"),
                space(fx, "P1-S", "P1", "STAIRS", "FX-S"), space(fx, "P2-S", "P2", "STAIRS", "FX-S"),
                space(fx, "P3-S", "P3", "STAIRS", "FX-S"),
                space(fx, "R2", "P2", "OFFICE", null), space(fx, "R3", "P3", "OFFICE", null),
                space(fx, "R1", "P1", "OFFICE", null)));

        BuildingDocument fy = buildings.save(MapFixtures.building("FY", List.of(),
                floor("P1", 1, Accessibility.STEP_FREE), floor("P2", 2, Accessibility.STEP_FREE)));
        spaces.saveAll(List.of(
                space(fy, "P1-S", "P1", "STAIRS", "FY-S"), space(fy, "P2-S", "P2", "STAIRS", "FY-S"),
                space(fy, "R2", "P2", "OFFICE", null)));
    }

    private ResultActions directions(String to, String building, String... more) throws Exception {
        var request = get("/api/map/directions").param("to", to).param("toBuilding", building);
        for (int i = 0; i < more.length; i += 2) {
            request.param(more[i], more[i + 1]);
        }
        return mockMvc.perform(request.with(jwt()
                .jwt(b -> b.subject("fixture-guest").claim("roles", List.of("ROLE_GUEST")))
                .authorities(new SimpleGrantedAuthority("ROLE_GUEST"))));
    }

    @Test
    @DisplayName("step-free floors and a lift that serves both: YES, and the lift comes before the stair")
    void yesWhenFloorsAreStepFreeAndALiftServes() throws Exception {
        directions("R2", "FX").andExpect(status().isOk())
                .andExpect(jsonPath("$.stepFree").value("YES"))
                .andExpect(jsonPath("$.steps[1].options", hasSize(2)))
                .andExpect(jsonPath("$.steps[1].options[0].verticalCode").value("FX-L"))
                .andExpect(jsonPath("$.steps[1].options[1].verticalCode").value("FX-S"));
        directions("R1", "FX").andExpect(status().isOk())
                .andExpect(jsonPath("$.stepFree").value("YES"))
                .andExpect(jsonPath("$.steps", hasSize(2)));
    }

    @Test
    @DisplayName("a destination on a stairs-only floor: NO")
    void noWhenTheDestinationIsStairsOnly() throws Exception {
        directions("R3", "FX").andExpect(status().isOk())
                .andExpect(jsonPath("$.stepFree").value("NO"))
                // Only the stair reaches P3; the lift stops at P2.
                .andExpect(jsonPath("$.steps[1].options", hasSize(1)))
                .andExpect(jsonPath("$.steps[1].options[0].verticalCode").value("FX-S"));
    }

    @Test
    @DisplayName("only a stair between step-free floors, with stepFree=true: no vertical step, and UNKNOWN, never NO")
    void unknownWhenOnlyStairsAreTied() throws Exception {
        directions("R2", "FY", "stepFree", "true").andExpect(status().isOk())
                .andExpect(jsonPath("$.steps", hasSize(2)))
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));
        directions("R2", "FY").andExpect(status().isOk())
                .andExpect(jsonPath("$.steps[1].options[0].typeCode").value("STAIRS"))
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));
    }

    @Test
    @DisplayName("a space of the invented placeholder campus: BUILDING, with no floor or wing")
    void placeholderSpaceIsOnlyKnownByItsBuilding() throws Exception {
        directions("302", "A").andExpect(status().isOk())
                .andExpect(jsonPath("$.precision").value("BUILDING"))
                .andExpect(jsonPath("$.destination.floorCode").doesNotExist())
                .andExpect(jsonPath("$.steps", hasSize(2)))
                .andExpect(jsonPath("$.steps[0].kind").value("ENTER"))
                .andExpect(jsonPath("$.steps[1].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.steps[1].floorCode").doesNotExist())
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));
    }
}
