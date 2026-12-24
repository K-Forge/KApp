package co.edu.konradlorenz.kapp.map.migration;

import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.web.dto.LayoutSpaceDto;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Update;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * The vertical codes (#213) reach a database the two ways it can get them: loaded fresh from the
 * snapshot, or written by {@link V018_VerticalCodes} on one that was loaded before them. The result
 * must be the same, except where somebody edited in the portal.
 *
 * <p>It runs against the surveyed campus, in its own container, and adds no building: the rules of
 * the migration are tried on the surveyed Edificio Central's own spaces.
 */
@SpringBootTest
@Testcontainers
class VerticalCodesMigrationTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private MongoTemplate mongo;

    /** What the snapshot says each space of the campus is tied to: {@code EC P3-ASC-BANOS} to its code. */
    private static Map<String, String> snapshotCodes() {
        Map<String, String> codes = new LinkedHashMap<>();
        for (SurveySnapshot.Building building : SurveySnapshot.load()) {
            for (SurveySnapshot.SnapshotFloor floor : building.floors()) {
                for (LayoutSpaceDto space : floor.spaces()) {
                    if (space.verticalCodeOrNull() != null) {
                        codes.put(building.code() + " " + space.code(), space.verticalCodeOrNull());
                    }
                }
            }
        }
        return codes;
    }

    private Map<String, String> storedCodes() {
        Map<String, String> codes = new LinkedHashMap<>();
        mongo.findAll(SpaceDocument.class).stream().filter(s -> s.verticalCode() != null)
                .sorted((a, b) -> (a.buildingCode() + a.code()).compareTo(b.buildingCode() + b.code()))
                .forEach(s -> codes.put(s.buildingCode() + " " + s.code(), s.verticalCode()));
        return codes;
    }

    private SpaceDocument space(String building, String code) {
        return mongo.findOne(query(where("buildingCode").is(building).and("code").is(code)), SpaceDocument.class);
    }

    private void setCode(String building, String code, String verticalCode) {
        mongo.updateFirst(query(where("buildingCode").is(building).and("code").is(code)),
                Update.update("verticalCode", verticalCode), SpaceDocument.class);
    }

    /** Back to a database freshly loaded from the snapshot, whatever an earlier test did. */
    @BeforeEach
    void backToFresh() {
        mongo.updateMulti(query(where("verticalCode").exists(true)), new Update().unset("verticalCode"),
                SpaceDocument.class);
        snapshotCodes().forEach((key, code) -> {
            String[] at = key.split(" ", 2);
            setCode(at[0], at[1], code);
        });
        mongo.updateMulti(query(where("typeCode").is("CLASSROOM").and("code").is("P3-ASC-BANOS")),
                new Update().set("typeCode", "ELEVATOR"), SpaceDocument.class);
    }

    @Test
    @DisplayName("a database loaded from the snapshot has every code of the table, and the migration had nothing left to do")
    void aFreshDatabaseHasThem() {
        assertThat(storedCodes()).isEqualTo(snapshotCodes());
        assertThat(V018_VerticalCodes.apply(mongo, VerticalCodeTable.CORES)).isZero();
        assertThat(storedCodes()).hasSize(78).isEqualTo(snapshotCodes());
    }

    @Test
    @DisplayName("a database that was loaded before the codes ends with the same ones, and CPC1's P1 stairs have none")
    void anExistingDatabaseEndsTheSame() {
        mongo.updateMulti(query(where("verticalCode").exists(true)), new Update().unset("verticalCode"),
                SpaceDocument.class);
        assertThat(storedCodes()).isEmpty();

        assertThat(V018_VerticalCodes.apply(mongo, VerticalCodeTable.CORES)).isEqualTo(78);

        assertThat(storedCodes()).isEqualTo(snapshotCodes());
        assertThat(space("CPC1", "P1-ESC-PRINCIPAL").verticalCode()).isNull();
        assertThat(space("CPC1", "P1-ESC-EMERGENCIA").verticalCode()).isNull();
        assertThat(space("CPC1", "P1-ASC").verticalCode()).isEqualTo("CPC1-ASC");
        assertThat(V018_VerticalCodes.apply(mongo, VerticalCodeTable.CORES)).as("a second run").isZero();
    }

    @Test
    @DisplayName("it changes nothing else: not a space's updatedAt, and not a floor's version")
    void itChangesNothingElse() {
        Map<String, SpaceDocument> before = new HashMap<>();
        mongo.findAll(SpaceDocument.class).forEach(s -> before.put(s.buildingCode() + " " + s.code(), s));
        Map<String, Long> versions = new HashMap<>();
        mongo.findAll(BuildingDocument.class).forEach(b -> b.floors()
                .forEach(f -> versions.put(b.code() + " " + f.code(), f.version())));
        mongo.updateMulti(query(where("verticalCode").exists(true)), new Update().unset("verticalCode"),
                SpaceDocument.class);

        V018_VerticalCodes.apply(mongo, VerticalCodeTable.CORES);

        mongo.findAll(SpaceDocument.class).forEach(after -> {
            SpaceDocument was = before.get(after.buildingCode() + " " + after.code());
            // The same space with the same code: the whole record is equal, updatedAt included.
            assertThat(after).as(after.buildingCode() + " " + after.code()).isEqualTo(was);
        });
        mongo.findAll(BuildingDocument.class).forEach(b -> b.floors().forEach(f ->
                assertThat(f.version()).as(b.code() + " " + f.code()).isEqualTo(versions.get(b.code() + " " + f.code()))));
    }

    @Test
    @DisplayName("it never overwrites a code somebody wrote, never writes on a space that is no longer a stair, lift or ramp, and never twice on a floor")
    void itLeavesWhatIsSomebodysAlone() {
        mongo.updateMulti(query(where("verticalCode").exists(true)), new Update().unset("verticalCode"),
                SpaceDocument.class);
        setCode("EC", "P2-ESC-PRINCIPAL", "MY-OWN-STAIR");
        // EC P3's lift of the baths became a classroom in the portal.
        mongo.updateFirst(query(where("buildingCode").is("EC").and("code").is("P3-ASC-BANOS")),
                new Update().set("typeCode", "CLASSROOM"), SpaceDocument.class);
        // P1's emergency stair holds EC-ESC-A, in other letters, so P1-12 cannot have it too.
        setCode("EC", "P1-ESC-EMERGENCIA", "ec-esc-a");

        assertThat(V018_VerticalCodes.apply(mongo, VerticalCodeTable.CORES)).isEqualTo(78 - 4);

        assertThat(space("EC", "P2-ESC-PRINCIPAL").verticalCode()).isEqualTo("MY-OWN-STAIR");
        assertThat(space("EC", "P3-ASC-BANOS").verticalCode()).isNull();
        assertThat(space("EC", "P1-ESC-EMERGENCIA").verticalCode()).isEqualTo("ec-esc-a");
        assertThat(space("EC", "P1-12").verticalCode()).isNull();
        assertThat(space("EC", "P2-14").verticalCode()).isEqualTo("EC-ESC-A");
        assertThat(space("EC", "P4-ESC-PRINCIPAL").verticalCode()).isEqualTo("EC-ESC-PRINCIPAL");
    }

    @Test
    @DisplayName("a building or a space that is not there is skipped")
    void missingThingsAreSkipped() {
        List<VerticalCodeTable.Core> cores = List.of(
                new VerticalCodeTable.Core("NOBUILDING", "NB-ESC", List.of("P1-ESC")),
                new VerticalCodeTable.Core("EC", "EC-ESC-ZZ", List.of("P1-NOSUCH", "P1-ESC-PRINCIPAL")));
        mongo.updateMulti(query(where("verticalCode").exists(true)), new Update().unset("verticalCode"),
                SpaceDocument.class);

        assertThat(V018_VerticalCodes.apply(mongo, cores)).isEqualTo(1);
        assertThat(space("EC", "P1-ESC-PRINCIPAL").verticalCode()).isEqualTo("EC-ESC-ZZ");
    }
}
