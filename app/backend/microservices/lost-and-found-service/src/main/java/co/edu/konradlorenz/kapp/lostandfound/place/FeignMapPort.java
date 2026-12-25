package co.edu.konradlorenz.kapp.lostandfound.place;

import feign.FeignException;
import org.springframework.stereotype.Component;

/**
 * Asks map-service. A {@code 404} is an answer (the code is not the map's); anything else, a timeout, a refused
 * connection, a {@code 5xx} or a {@code 401}, means the map could not say, and nothing is guessed: the place is not
 * accepted on trust.
 */
@Component
public class FeignMapPort implements MapPort {

    private final MapClient map;

    public FeignMapPort(MapClient map) {
        this.map = map;
    }

    @Override
    public ResolvedPlace resolve(String buildingCode, String floorCode, String spaceCode) {
        MapBuildingView building = ask("place.buildingCode", () -> map.building(buildingCode));
        // The map must answer about what was asked. Another building coming back means the request was not
        // the one sent, or the map is not the one expected: the place is not accepted on that.
        if (building.code() == null || !building.code().equalsIgnoreCase(buildingCode)) {
            throw new MapUnavailableException(new IllegalStateException("the map answered another building"));
        }
        if (floorCode == null) {
            return new ResolvedPlace(building.code(), building.name(), null, null, null, null);
        }
        MapBuildingView.Floor floor = building.floors().stream()
                .filter(f -> floorCode.equals(f.code())).findFirst()
                .orElseThrow(() -> new UnknownPlaceException("place.floorCode", "the building has no such floor"));
        if (spaceCode == null) {
            return new ResolvedPlace(building.code(), building.name(), floor.code(), floor.name(), null, null);
        }
        MapSpaceView space = ask("place.spaceCode", () -> map.space(spaceCode, building.code()));
        if (space.code() == null || !space.code().equalsIgnoreCase(spaceCode) || space.buildingCode() == null
                || !space.buildingCode().equalsIgnoreCase(building.code())) {
            throw new MapUnavailableException(new IllegalStateException("the map answered another space"));
        }
        if (!floor.code().equals(space.floorCode())) {
            throw new UnknownPlaceException("place.spaceCode", "the space is not on that floor");
        }
        return new ResolvedPlace(building.code(), building.name(), floor.code(), floor.name(), space.code(), space.name());
    }

    /** A 404 says which field the map does not know; anything else, or an empty answer, is "the map cannot say". */
    private static <T> T ask(String field, java.util.function.Supplier<T> call) {
        T answer;
        try {
            answer = call.get();
        } catch (FeignException.NotFound notFound) {
            throw new UnknownPlaceException(field, "the map does not know it");
        } catch (RuntimeException failed) {
            throw new MapUnavailableException(failed);
        }
        if (answer == null) {
            throw new MapUnavailableException(new IllegalStateException("the map answered nothing"));
        }
        return answer;
    }
}
