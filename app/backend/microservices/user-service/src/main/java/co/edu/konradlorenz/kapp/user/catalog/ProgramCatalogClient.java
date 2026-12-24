package co.edu.konradlorenz.kapp.user.catalog;

import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;

/**
 * The academic catalog, in semaphore-service: what a program is called (#143).
 *
 * <p>Called with the student's own bearer token, forwarded by {@link ProgramCatalogClientConfig}:
 * the catalog is a public API every profile role may read, so no internal secret is needed.
 */
@FeignClient(
        name = "semaphore-service",
        url = "${kapp.user.semaphore-service-url:http://semaphore-service:8083}",
        configuration = ProgramCatalogClientConfig.class)
public interface ProgramCatalogClient {

    @GetMapping("/api/catalog/programs/{programCode}")
    CatalogProgram program(@PathVariable("programCode") String programCode);

    /** The part of the catalog's {@code Program} this service reads. */
    record CatalogProgram(String code, String name) {
    }
}
