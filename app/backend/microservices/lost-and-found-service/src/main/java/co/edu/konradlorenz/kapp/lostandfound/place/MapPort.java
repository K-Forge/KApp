package co.edu.konradlorenz.kapp.lostandfound.place;

/**
 * What this service needs from the map: to confirm a place and name it. A port, so tests use a fake and the map
 * can change how it is reached without touching the rules.
 */
public interface MapPort {

    /**
     * @param floorCode may be null; {@code spaceCode} too, and only with a floor
     * @throws UnknownPlaceException when the map does not know a code, or the space is not on that floor
     * @throws MapUnavailableException when the map cannot answer
     */
    ResolvedPlace resolve(String buildingCode, String floorCode, String spaceCode);
}
