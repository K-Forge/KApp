package co.edu.konradlorenz.kapp.lostandfound.place;

import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;

/**
 * Reads the places from {@code map-service}, which owns them. The caller's own token goes along, added by
 * {@code common}'s {@code KappFeignAutoConfiguration}: every member may read the map. This is the one Feign edge
 * of this service (named in AGENTS.md); see {@link FeignMapPort} for how a failure is handled.
 */
@FeignClient(name = "map-service", url = "${kapp.lost-and-found.map-service-url}", path = "/api/map")
public interface MapClient {

    @GetMapping("/buildings/{code}")
    MapBuildingView building(@PathVariable("code") String code);

    @GetMapping("/spaces/{code}")
    MapSpaceView space(@PathVariable("code") String code, @RequestParam("buildingCode") String buildingCode);
}
