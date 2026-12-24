package co.edu.konradlorenz.kapp.semaphore.migration;

import co.edu.konradlorenz.kapp.semaphore.domain.Pensum;
import co.edu.konradlorenz.kapp.semaphore.domain.PensumCourse;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.mongodb.core.MongoTemplate;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Adds the four prerequisites the printed plans draw between elective slots, which the seed used to
 * drop because a prerequisite could only name a fixed course: Matemáticas 1017, Énfasis I → II → III,
 * and Psicología 2020, Área profesional I → II → Práctica profesional Área Electiva.
 *
 * <p>The seed files carry them now, so a fresh database is right from the start and this finds
 * nothing to do. It is for the databases that already ran {@code V006}.
 *
 * <h2>Only where the pensum still reads as the seed left it</h2>
 * An item is touched only while its prerequisites are still empty and the item it would require is
 * still in the pensum. A plan somebody has edited in the admin portal, one that already has the
 * prerequisite, or one that no longer has either item, is left alone, and running this twice does
 * nothing the second time. The way back removes a prerequisite only where it is exactly the one
 * added here.
 *
 * <p>Change units are append-only. Never edit one that has run; add a new one.
 */
@ChangeUnit(id = "semaphore-prerequisites-between-slots-v011", order = "011", author = "kapp")
public class V011_KeepThePrerequisitesBetweenSlots {

    private static final Logger log = LoggerFactory.getLogger(V011_KeepThePrerequisitesBetweenSlots.class);

    /** pensumCode -> (item -> the one item it requires). */
    static final Map<String, Map<String, String>> DRAWN = Map.of(
            "1017", Map.of("22344", "22144", "22544", "22344"),
            "PSI-2020", Map.of("P5806", "P5706", "P5905", "P5806"));

    @Execution
    public void add(MongoTemplate mongo) {
        apply(mongo, true);
    }

    @RollbackExecution
    public void remove(MongoTemplate mongo) {
        apply(mongo, false);
    }

    private void apply(MongoTemplate mongo, boolean adding) {
        List<String> updated = new ArrayList<>();
        for (Map.Entry<String, Map<String, String>> plan : DRAWN.entrySet()) {
            Pensum stored = mongo.findById(plan.getKey(), Pensum.class);
            if (stored == null) {
                continue;
            }
            Pensum rewritten = withPrerequisites(stored, plan.getValue(), adding);
            if (rewritten != stored) {
                mongo.save(rewritten);
                updated.add(stored.pensumCode());
            }
        }
        log.info("Prerequisites between elective slots {} in {}", adding ? "added" : "removed", updated);
    }

    /**
     * @return the rewritten pensum, or the same instance - by identity - when nothing needs to move
     */
    static Pensum withPrerequisites(Pensum pensum, Map<String, String> drawn, boolean adding) {
        Map<String, PensumCourse> items = pensum.byPensumItemCode();
        List<PensumCourse> courses = new ArrayList<>();
        boolean changed = false;
        for (PensumCourse c : pensum.courses()) {
            String required = drawn.get(c.pensumItemCode());
            PensumCourse next = c;
            if (required != null) {
                if (adding && c.prerequisites().isEmpty() && items.containsKey(required)) {
                    next = withPrerequisites(c, List.of(required));
                } else if (!adding && c.prerequisites().equals(List.of(required))) {
                    next = withPrerequisites(c, List.of());
                }
            }
            changed |= next != c;
            courses.add(next);
        }
        if (!changed) {
            return pensum;
        }
        return new Pensum(pensum.pensumCode(), pensum.programCode(), pensum.programName(),
                pensum.faculty(), pensum.reform(), pensum.status(), pensum.totalCredits(),
                pensum.totalHours(), pensum.levels(), pensum.areas(), courses);
    }

    private static PensumCourse withPrerequisites(PensumCourse c, List<String> prerequisites) {
        return new PensumCourse(c.pensumItemCode(), c.name(), c.level(), c.credits(), c.weeklyHours(),
                c.area(), c.electiveSlot(), prerequisites, c.sinuCode());
    }
}
