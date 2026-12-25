package co.edu.konradlorenz.kapp.lostandfound.web.dto;

/**
 * A place by the map's codes, with the names for the screen. The names are null until the places are checked against
 * map-service (the next step), which is also when the codes stop being taken on trust.
 */
public record PlaceDto(String buildingCode, String buildingName, String floorCode, String floorName,
                       String spaceCode, String spaceName) {
}
