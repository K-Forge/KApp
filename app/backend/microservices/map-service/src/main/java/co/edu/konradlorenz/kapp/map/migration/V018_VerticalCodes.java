package co.edu.konradlorenz.kapp.map.migration;

import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceCategory;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceTypeDocument;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Update;

import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * Ties the stairs, lifts and ramps of the surveyed campus to the same one on the other floors, once
 * (#213): sets the {@code verticalCode} of {@link VerticalCodeTable}.
 *
 * <p>A database that never loaded the snapshot with these codes gets them here, and a fresh one gets
 * them from the snapshot itself, so both end up the same. It writes a code on a space only when
 * <ul>
 *   <li>the space has none: a code somebody typed in the portal, or took off, is theirs;</li>
 *   <li>its type is still of the {@code CIRCULATION} category: somebody may have changed it;</li>
 *   <li>no other space on its floor already holds that code, so a floor never has it twice.</li>
 * </ul>
 * A space or a building that is not there is skipped. Nothing else of the space changes: not its
 * {@code updatedAt}, because a floor whose spaces were never edited is one the snapshot may still
 * redraw ({@link V007_TracedCampus}), and not its floor's {@code version}.
 *
 * <p><b>The floor's version is not raised, on purpose.</b> The {@code ETag} of every read of the map
 * is a hash of the answer ({@code MapEtagConfig}), not a counter, so the answers that now carry
 * {@code verticalCode} already have a new tag and the clients read them again. What the version
 * would do is wrong: it is the floor editor's lock, so an editor open on any of these floors would
 * be told it is stale for no reason, and it tells {@link V007_TracedCampus} that somebody worked on
 * the floor, which would send the next redraw of each of these floors through a merge instead.
 *
 * <p>Runs only with the survey on ({@code kapp.map.survey-seed}): without it there is no surveyed
 * campus to tie.
 */
@ChangeUnit(id = "map-vertical-codes-v018", order = "018", author = "kapp")
public class V018_VerticalCodes {

    private static final Logger log = LoggerFactory.getLogger(V018_VerticalCodes.class);

    @Execution
    public void execute(MongoTemplate mongo, Environment environment) {
        if (!environment.getProperty(V007_TracedCampus.ENABLED, Boolean.class, true)) {
            log.info("No vertical code written: {} is false", V007_TracedCampus.ENABLED);
            return;
        }
        log.info("Vertical codes: {} space(s) tied now", apply(mongo, VerticalCodeTable.CORES));
    }

    /** Nothing to undo: a code written here is the same one the snapshot carries. */
    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        // Nothing to undo.
    }

    /** @return how many spaces got a code now */
    static int apply(MongoTemplate mongo, List<VerticalCodeTable.Core> cores) {
        Map<String, SpaceCategory> categories = new HashMap<>();
        mongo.findAll(SpaceTypeDocument.class).forEach(type -> categories.put(type.code(), type.category()));

        int tied = 0;
        Map<String, List<SpaceDocument>> building = new HashMap<>();
        for (VerticalCodeTable.Core core : cores) {
            BuildingDocument stored = mongo.findOne(query(where("code").is(core.building())), BuildingDocument.class);
            if (stored == null) {
                log.info("Vertical code {} not written: building {} is not there", core.verticalCode(), core.building());
                continue;
            }
            List<SpaceDocument> spaces = building.computeIfAbsent(core.building(),
                    code -> mongo.find(query(where("buildingId").is(stored.id())), SpaceDocument.class));
            for (String code : core.spaces()) {
                SpaceDocument space = spaces.stream().filter(s -> s.code().equals(code)).findFirst().orElse(null);
                if (space == null) {
                    log.info("Vertical code {} not written on {} {}: the space is not there", core.verticalCode(),
                            core.building(), code);
                } else if (tie(mongo, space, core.verticalCode(), categories, spaces)) {
                    tied++;
                }
            }
        }
        return tied;
    }

    private static boolean tie(MongoTemplate mongo, SpaceDocument space, String verticalCode,
                               Map<String, SpaceCategory> categories, List<SpaceDocument> building) {
        if (space.verticalCode() != null && !space.verticalCode().isBlank()) {
            return false;
        }
        if (categories.get(space.typeCode()) != SpaceCategory.CIRCULATION) {
            log.info("Vertical code {} not written on {} {}: it is no longer a stair, lift or ramp",
                    verticalCode, space.buildingCode(), space.code());
            return false;
        }
        Set<String> held = new HashSet<>();
        building.stream().filter(s -> s.floorCode().equals(space.floorCode()) && s.verticalCode() != null)
                .forEach(s -> held.add(s.verticalCode().toUpperCase(Locale.ROOT)));
        if (held.contains(verticalCode.toUpperCase(Locale.ROOT))) {
            log.info("Vertical code {} not written on {} {}: another space of {} already has it", verticalCode,
                    space.buildingCode(), space.code(), space.floorCode());
            return false;
        }
        mongo.updateFirst(query(where("id").is(space.id()).and("verticalCode").in(null, "")),
                Update.update("verticalCode", verticalCode), SpaceDocument.class);
        // What the next space of the same floor is checked against.
        building.replaceAll(s -> s.id().equals(space.id()) ? withCode(s, verticalCode) : s);
        return true;
    }

    private static SpaceDocument withCode(SpaceDocument s, String verticalCode) {
        return new SpaceDocument(s.id(), s.code(), s.doorCode(), s.baseCode(), s.wing(), s.name(), s.typeCode(),
                s.buildingId(), s.buildingCode(), s.campus(), s.floorCode(), s.floorLevel(), s.aliases(), s.shape(),
                s.doors(), s.accessVia(), s.accessibility(), s.note(), s.capacity(), s.placeholder(), s.createdAt(),
                s.updatedAt(), verticalCode);
    }
}
