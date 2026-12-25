package co.edu.konradlorenz.kapp.map.migration;

import co.edu.konradlorenz.kapp.map.web.dto.LayoutSpaceDto;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * The table of vertical codes (#213) against the snapshot, with no database: the snapshot carries
 * exactly the codes the table lists and none more, so a fresh database and one that went through
 * {@link V018_VerticalCodes} are the same.
 */
class VerticalCodeTableTest {

    private static final List<SurveySnapshot.Building> SNAPSHOT = SurveySnapshot.load();

    /** Stairs, lifts and ramps the data comment on #213 leaves out until somebody checks them in the building. */
    private static final Map<String, List<String>> LEFT_OUT = Map.of(
            "CPC1", List.of("P1-ESC-PRINCIPAL", "P1-ESC-EMERGENCIA", "P1-27"),
            "EC", List.of("P5-ESC-NORTE", "P2-24", "P1-ASC-NORTE", "P1-AUD-ESCALERA", "P1-9A-ESCALERA",
                    "P1-9A-RAMPA", "P1-RAMPA-VEHICULAR"),
            "JAAB", List.of("MEZZ-ESC"),
            "BI", List.of("P1-04", "P2-31"),
            "MU", List.of("P0-10", "P1-ESC-EXTERIOR"));

    private record Placed(String floor, LayoutSpaceDto space) {
    }

    private static Map<String, Placed> spacesOf(String building) {
        Map<String, Placed> byCode = new HashMap<>();
        SNAPSHOT.stream().filter(b -> b.code().equals(building)).flatMap(b -> b.floors().stream())
                .forEach(f -> f.spaces().forEach(s -> byCode.put(s.code(), new Placed(f.code(), s))));
        return byCode;
    }

    @Test
    @DisplayName("every space of the table is in the snapshot's building, a stair, a lift or a ramp, and carries its core's code")
    void everySpaceOfTheTableCarriesItsCode() {
        for (VerticalCodeTable.Core core : VerticalCodeTable.CORES) {
            Map<String, Placed> spaces = spacesOf(core.building());
            assertThat(spaces).as(core.building() + " is in the snapshot").isNotEmpty();
            Set<String> floors = new HashSet<>();
            Set<String> types = new HashSet<>();
            for (String code : core.spaces()) {
                Placed placed = spaces.get(code);
                assertThat(placed).as(core.verticalCode() + ": " + code + " is in the snapshot").isNotNull();
                assertThat(placed.space().verticalCode()).as(code).isEqualTo(core.verticalCode());
                assertThat(floors.add(placed.floor())).as(core.verticalCode() + " is on " + placed.floor() + " once")
                        .isTrue();
                types.add(placed.space().typeCode());
            }
            assertThat(types).as(core.verticalCode() + " is one kind of space")
                    .hasSize(1).first().isIn("STAIRS", "ELEVATOR", "RAMP");
        }
    }

    @Test
    @DisplayName("the snapshot carries no code the table does not list")
    void theSnapshotCarriesNothingElse() {
        Map<String, String> listed = new HashMap<>();
        VerticalCodeTable.CORES.forEach(c -> c.spaces().forEach(s -> listed.put(c.building() + " " + s, c.verticalCode())));
        Map<String, String> carried = new HashMap<>();
        for (SurveySnapshot.Building building : SNAPSHOT) {
            building.floors().forEach(f -> f.spaces().stream().filter(s -> s.verticalCodeOrNull() != null)
                    .forEach(s -> carried.put(building.code() + " " + s.code(), s.verticalCode())));
        }
        assertThat(carried).isEqualTo(listed);
        assertThat(carried).hasSize(78);
    }

    @Test
    @DisplayName("what the issue leaves out stays untied, and CPC1's P1 stairs most of all")
    void leftOutStaysUntied() {
        LEFT_OUT.forEach((building, codes) -> {
            Map<String, Placed> spaces = spacesOf(building);
            for (String code : codes) {
                assertThat(spaces).as(building + " " + code).containsKey(code);
                assertThat(spaces.get(code).space().verticalCodeOrNull()).as(building + " " + code).isNull();
            }
        });
        assertThat(VerticalCodeTable.CORES.stream().filter(c -> c.building().equals("CPC1"))
                .flatMap(c -> c.spaces().stream()))
                .as("CPC1: only its lift is on P1").noneMatch(s -> s.startsWith("P1-ESC"))
                .contains("P1-ASC");
    }

    @Test
    @DisplayName("a floor holds each code once and the core's codes of one building are all different")
    void eachCodeOncePerFloor() {
        assertThat(VerticalCodeTable.CORES.stream().map(VerticalCodeTable.Core::verticalCode)
                .collect(Collectors.toList())).doesNotHaveDuplicates();
        for (SurveySnapshot.Building building : SNAPSHOT) {
            building.floors().forEach(floor -> assertThat(floor.spaces().stream()
                    .map(LayoutSpaceDto::verticalCodeOrNull).filter(c -> c != null).toList())
                    .as(building.code() + " " + floor.code()).doesNotHaveDuplicates());
        }
    }

    @Test
    @DisplayName("a lift has one name on every floor it serves (#392)")
    void aLiftHasOneNameOnEveryFloor() {
        for (SurveySnapshot.Building building : SNAPSHOT) {
            Map<String, Set<String>> names = new HashMap<>();
            building.floors().forEach(f -> f.spaces().stream()
                    .filter(s -> s.verticalCodeOrNull() != null && "ELEVATOR".equals(s.typeCode()))
                    .forEach(s -> names.computeIfAbsent(s.verticalCode(), c -> new HashSet<>()).add(s.name())));
            names.forEach((verticalCode, spelled) -> assertThat(spelled)
                    .as(building.code() + " " + verticalCode + " is named the same on every floor").hasSize(1));
        }
    }

    @Test
    @DisplayName("Edificio Central's two lifts carry the agreed names, and every name they had stays as an alias")
    void centralLiftsKeepTheirOldNamesAsAliases() {
        Map<String, Placed> spaces = spacesOf("EC");
        Map<String, String> agreed = Map.of(
                "-ASC-BANOS", "Ascensor grande (junto a los baños)",
                "-ASC-CENTRAL", "Ascensores pequeños (junto a las escaleras)");
        Map<String, Set<String>> formerly = Map.of(
                "-ASC-BANOS", Set.of("ascensor central", "ascensor de los baños"),
                "-ASC-CENTRAL", Set.of("ascensores centrales"));
        agreed.forEach((suffix, name) -> {
            for (int floor = 1; floor <= 8; floor++) {
                LayoutSpaceDto lift = spaces.get("P" + floor + suffix).space();
                assertThat(lift.name()).as("P" + floor + suffix).isEqualTo(name);
                // P1 was the only floor to call the large lift "Ascensor central"; the others said "de los baños".
                assertThat(lift.aliases()).as("P" + floor + suffix + " aliases")
                        .anyMatch(alias -> formerly.get(suffix).contains(alias));
            }
        });
        assertThat(spaces.get("P1-ASC-NORTE").space().name()).as("the north lift is not renamed").isEqualTo("Ascensor norte");
    }
}
