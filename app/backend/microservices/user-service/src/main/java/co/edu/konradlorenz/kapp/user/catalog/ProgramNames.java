package co.edu.konradlorenz.kapp.user.catalog;

import feign.FeignException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

/**
 * A program's display name, from the catalog (#143).
 *
 * <p>SINU says which program a student is in; the catalog says what it is called. SINU types names
 * in sentence case ("Ingeniería de sistemas") and the catalog keeps the published name ("Ingeniería
 * de Sistemas", "Maestría en Ciencia de Datos e IA"), which no casing rule can rebuild. So the
 * profile shows the catalog's name, and the semáforo, which reads the catalog, agrees with it.
 *
 * <p>Names are kept an hour: they change with a new pensum, not between two requests. When the
 * catalog does not know the program, or cannot be reached, the answer is empty and the caller keeps
 * SINU's own spelling. An unreachable catalog is not remembered, so it is asked again next time.
 */
@Component
public class ProgramNames {

    private static final Logger log = LoggerFactory.getLogger(ProgramNames.class);

    static final Duration KEPT_FOR = Duration.ofHours(1);

    private final ProgramCatalogClient catalog;
    private final Clock clock;
    private final Map<String, Known> known = new ConcurrentHashMap<>();

    @Autowired
    public ProgramNames(ProgramCatalogClient catalog) {
        this(catalog, Clock.systemUTC());
    }

    ProgramNames(ProgramCatalogClient catalog, Clock clock) {
        this.catalog = catalog;
        this.clock = clock;
    }

    public Optional<String> nameOf(String programCode) {
        if (programCode == null || programCode.isBlank()) {
            return Optional.empty();
        }
        Instant now = clock.instant();
        Known cached = known.get(programCode);
        if (cached != null && cached.until().isAfter(now)) {
            return cached.name();
        }
        try {
            Optional<String> name = Optional.ofNullable(catalog.program(programCode))
                    .map(ProgramCatalogClient.CatalogProgram::name)
                    .filter(n -> !n.isBlank());
            name.ifPresent(found -> known.put(programCode, new Known(name, now.plus(KEPT_FOR))));
            return name;
        } catch (FeignException.NotFound e) {
            log.info("The catalog has no program {}: SINU's name is shown", programCode);
            known.put(programCode, new Known(Optional.empty(), now.plus(KEPT_FOR)));
            return Optional.empty();
        } catch (RuntimeException e) {
            log.warn("Could not read program {} from the catalog: SINU's name is shown this time ({})",
                    programCode, e.getMessage());
            return Optional.empty();
        }
    }

    private record Known(Optional<String> name, Instant until) {
    }
}
