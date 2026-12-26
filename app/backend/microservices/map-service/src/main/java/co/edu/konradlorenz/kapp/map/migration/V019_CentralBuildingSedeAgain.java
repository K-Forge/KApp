package co.edu.konradlorenz.kapp.map.migration;

import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.data.mongodb.core.MongoTemplate;

/**
 * Maps SINU's "Sede Principal" to the Edificio Central again, for a database that lost it.
 *
 * <p>V016 and V017 load the Edificio Central's floors once more, and that load used to rewrite the
 * building without its sedes, so the sede V015 had given it was gone: a timetable then named no
 * building for any class. The load keeps the sedes now; this puts back what it took away.
 *
 * <p>It is V015's own rule and nothing else: it acts only while the Edificio Central has no sede and
 * no other building has this one, so a mapping somebody made in the portal is never touched, and a
 * database that never lost it is left as it is.
 */
@ChangeUnit(id = "map-central-building-sede-again-v019", order = "019", author = "kapp")
public class V019_CentralBuildingSedeAgain {

    private static final Logger log = LoggerFactory.getLogger(V019_CentralBuildingSedeAgain.class);

    @Execution
    public void execute(MongoTemplate mongo, Environment environment) {
        if (!environment.getProperty(V007_TracedCampus.ENABLED, Boolean.class, true)) {
            log.info("No sede mapped: {} is false", V007_TracedCampus.ENABLED);
            return;
        }
        log.info("SINU's {} mapped again to building {}: {}", V015_CentralBuildingSede.SEDE,
                V015_CentralBuildingSede.BUILDING,
                V015_CentralBuildingSede.map(mongo) ? "yes" : "no, it was mapped already");
    }

    /** Nothing to undo: a sede somebody has since mapped is theirs. */
    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        // Nothing to undo.
    }
}
