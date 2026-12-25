package co.edu.konradlorenz.kapp.map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Directions on the real, surveyed campus (#300): the seeds as the dev server serves them, not rooms
 * invented to fit. {@code DirectionsFixtureTest} covers what the seeds cannot show yet, such as a floor
 * known to be step-free.
 *
 * <ul>
 *   <li>Edificio Central: no teaching room has a place on its floor, so a classroom is {@code WING};</li>
 *   <li>Medio Universitario: a drawn room, whose only way up is a stair;</li>
 *   <li>CPC1: its stairs start at P2, so from the entrance on P1 only its lift is named.</li>
 * </ul>
 */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class DirectionsTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private MockMvc mockMvc;

    private static RequestPostProcessor student() {
        return jwt().jwt(b -> b.subject("directions-student").claim("roles", List.of("ROLE_STUDENT")))
                .authorities(new SimpleGrantedAuthority("ROLE_STUDENT"));
    }

    private ResultActions directions(String to, String toBuilding, String... more) throws Exception {
        var request = get("/api/map/directions").param("to", to).param("toBuilding", toBuilding);
        for (int i = 0; i < more.length; i += 2) {
            request.param(more[i], more[i + 1]);
        }
        return mockMvc.perform(request.with(student()));
    }

    @Test
    @DisplayName("an EC classroom nobody has placed: WING, the entrance on P1, then every core that reaches P4, lifts first")
    void ecClassroomIsOnlyKnownByItsWing() throws Exception {
        directions("405", "EC")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.precision").value("WING"))
                .andExpect(jsonPath("$.walk").doesNotExist())
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"))
                .andExpect(jsonPath("$.destination.name").value("Aula 405"))
                .andExpect(jsonPath("$.destination.floorCode").value("P4"))
                .andExpect(jsonPath("$.steps", hasSize(3)))
                .andExpect(jsonPath("$.steps[0].kind").value("ENTER"))
                .andExpect(jsonPath("$.steps[0].floorCode").value("P1"))
                .andExpect(jsonPath("$.steps[0].entrances[0].spaceCode").value("P1-ENTRADA-NORTE"))
                .andExpect(jsonPath("$.steps[0].entrances[1].spaceCode").value("P1-ENTRADA-SUR"))
                .andExpect(jsonPath("$.steps[0].entrances[1].name").value("Entrada sur"))
                .andExpect(jsonPath("$.steps[1].kind").value("TAKE_VERTICAL"))
                .andExpect(jsonPath("$.steps[1].fromFloorCode").value("P1"))
                .andExpect(jsonPath("$.steps[1].toFloorCode").value("P4"))
                // Lifts, then stairs, each by verticalCode. EC-ESC-A reaches P1 and P2 only, and B and C
                // reach P3 to P5 only: none of them serves P1 to P4, so none is named.
                .andExpect(jsonPath("$.steps[1].options", hasSize(4)))
                .andExpect(jsonPath("$.steps[1].options[0].verticalCode").value("EC-ASC-BANOS"))
                .andExpect(jsonPath("$.steps[1].options[1].verticalCode").value("EC-ASC-CENTRAL"))
                .andExpect(jsonPath("$.steps[1].options[2].verticalCode").value("EC-ESC-EMERGENCIA"))
                .andExpect(jsonPath("$.steps[1].options[3].verticalCode").value("EC-ESC-PRINCIPAL"))
                .andExpect(jsonPath("$.steps[1].options[3].fromSpaceCode").value("P1-ESC-PRINCIPAL"))
                .andExpect(jsonPath("$.steps[1].options[3].toSpaceCode").value("P4-ESC-PRINCIPAL"))
                .andExpect(jsonPath("$.steps[2].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.steps[2].floorCode").value("P4"))
                .andExpect(jsonPath("$.steps[2].wing").value("C"));
    }

    @Test
    @DisplayName("stepFree=true leaves the stairs out, and the answer is the same every time")
    void stepFreeLeavesStairsOut() throws Exception {
        directions("405", "EC", "stepFree", "true")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.steps[1].options", hasSize(2)))
                .andExpect(jsonPath("$.steps[1].options[0].typeCode").value("ELEVATOR"))
                .andExpect(jsonPath("$.steps[1].options[1].typeCode").value("ELEVATOR"))
                // Every floor is UNKNOWN today, so even a lift does not make it YES.
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));

        String first = directions("405", "EC").andReturn().getResponse().getContentAsString();
        String second = directions("405", "EC").andReturn().getResponse().getContentAsString();
        assertThat(second).isEqualTo(first);
    }

    @Test
    @DisplayName("a drawn MU room from another building: ROOM, a walk, and MU's one stair; stepFree=true names none")
    void muRoomIsPlacedAndReachedByStairs() throws Exception {
        directions("P2-SALA-COMPUTO-1", "MU", "fromBuilding", "BI")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.precision").value("ROOM"))
                .andExpect(jsonPath("$.walk.metres").isNumber())
                .andExpect(jsonPath("$.walk.minutes").isNumber())
                .andExpect(jsonPath("$.steps", hasSize(4)))
                .andExpect(jsonPath("$.steps[0].kind").value("WALK_TO_BUILDING"))
                .andExpect(jsonPath("$.steps[0].fromBuildingCode").value("BI"))
                .andExpect(jsonPath("$.steps[0].buildingCode").value("MU"))
                .andExpect(jsonPath("$.steps[1].kind").value("ENTER"))
                .andExpect(jsonPath("$.steps[1].floorCode").value("P0"))
                .andExpect(jsonPath("$.steps[1].entrances[0].spaceCode").value("P0-ENTRADA"))
                .andExpect(jsonPath("$.steps[2].kind").value("TAKE_VERTICAL"))
                .andExpect(jsonPath("$.steps[2].options", hasSize(1)))
                .andExpect(jsonPath("$.steps[2].options[0].verticalCode").value("MU-ESC"))
                .andExpect(jsonPath("$.steps[2].options[0].typeCode").value("STAIRS"))
                .andExpect(jsonPath("$.steps[3].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.steps[3].wing").doesNotExist());

        directions("P2-SALA-COMPUTO-1", "MU", "stepFree", "true")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.steps", hasSize(2)))
                .andExpect(jsonPath("$.steps[0].kind").value("ENTER"))
                .andExpect(jsonPath("$.steps[1].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.steps[1].floorCode").value("P2"))
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));
    }

    @Test
    @DisplayName("CPC1 from its entrance on P1: its stairs are not joined to P1, only the lift is named")
    void cpc1FromP1NamesOnlyTheLift() throws Exception {
        directions("P4-CLINIKLAB", "CPC1")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.precision").value("FLOOR"))
                .andExpect(jsonPath("$.steps[0].floorCode").value("P1"))
                .andExpect(jsonPath("$.steps[1].kind").value("TAKE_VERTICAL"))
                .andExpect(jsonPath("$.steps[1].options", hasSize(1)))
                .andExpect(jsonPath("$.steps[1].options[0].verticalCode").value("CPC1-ASC"))
                .andExpect(jsonPath("$.steps[1].options[0].typeCode").value("ELEVATOR"))
                .andExpect(jsonPath("$.steps[2].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.steps[2].floorCode").value("P4"))
                .andExpect(jsonPath("$.steps[2].wing").doesNotExist());
    }

    @Test
    @DisplayName("the same code in two buildings: toBuilding picks one, and a code the building lacks is 404")
    void sameCodeInTwoBuildings() throws Exception {
        directions("P1-ESC", "MU").andExpect(status().isOk())
                .andExpect(jsonPath("$.destination.buildingCode").value("MU"));
        directions("P1-ESC", "BI").andExpect(status().isOk())
                .andExpect(jsonPath("$.destination.buildingCode").value("BI"));
        directions("P1-ESC", "EC").andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("from a room of the same building: no walk and no ENTER, the trip starts on that room's floor, with names")
    void fromARoomOfTheSameBuilding() throws Exception {
        directions("201", "EC", "fromBuilding", "EC", "from", "501")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.walk").doesNotExist())
                .andExpect(jsonPath("$.destination.floorName").value("Piso 2"))
                .andExpect(jsonPath("$.destination.buildingAddress").value("Cra. 9 Bis # 62-43"))
                .andExpect(jsonPath("$.steps", hasSize(2)))
                .andExpect(jsonPath("$.steps[0].kind").value("TAKE_VERTICAL"))
                .andExpect(jsonPath("$.steps[0].fromFloorCode").value("P5"))
                .andExpect(jsonPath("$.steps[0].fromFloorName").value("Piso 5"))
                .andExpect(jsonPath("$.steps[0].toFloorCode").value("P2"))
                // EC-ESC-B and C reach P3 to P5 only: P2 is not theirs, so they are not named.
                .andExpect(jsonPath("$.steps[0].options", hasSize(4)))
                .andExpect(jsonPath("$.steps[0].options[0].name").value("Ascensor grande (junto a los baños)"))
                .andExpect(jsonPath("$.steps[0].options[3].verticalCode").value("EC-ESC-PRINCIPAL"))
                .andExpect(jsonPath("$.steps[1].kind").value("FIND_SPACE"));
    }

    @Test
    @DisplayName("from a room on the same floor: only FIND_SPACE")
    void fromARoomOnTheSameFloor() throws Exception {
        directions("502", "EC", "fromBuilding", "EC", "from", "501")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.steps", hasSize(1)))
                .andExpect(jsonPath("$.steps[0].kind").value("FIND_SPACE"));
    }

    @Test
    @DisplayName("inside the building with no from: only FIND_SPACE, and nothing about where the person is is guessed")
    void insideWithoutFrom() throws Exception {
        directions("405", "EC", "fromBuilding", "EC")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.steps", hasSize(1)))
                .andExpect(jsonPath("$.steps[0].kind").value("FIND_SPACE"))
                .andExpect(jsonPath("$.stepFree").value("UNKNOWN"));
    }

    @Test
    @DisplayName("from is ignored when the person starts in another building, and unknown when it is not there")
    void fromCountsOnlyInTheSameBuilding() throws Exception {
        String withFrom = directions("405", "EC", "fromBuilding", "BI", "from", "no-existe")
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String without = directions("405", "EC", "fromBuilding", "BI").andReturn().getResponse().getContentAsString();
        assertThat(withFrom).isEqualTo(without);
        directions("405", "EC", "fromBuilding", "EC", "from", "no-existe").andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("an unknown space, building or origin is 404; no toBuilding is 400")
    void unknownThingsAreNotFound() throws Exception {
        directions("ZZ-NO-EXISTE", "EC").andExpect(status().isNotFound());
        directions("405", "ZZ").andExpect(status().isNotFound());
        directions("405", "EC", "fromBuilding", "ZZ").andExpect(status().isNotFound());
        mockMvc.perform(get("/api/map/directions").param("to", "405").with(student()))
                .andExpect(status().isBadRequest());
    }
}
