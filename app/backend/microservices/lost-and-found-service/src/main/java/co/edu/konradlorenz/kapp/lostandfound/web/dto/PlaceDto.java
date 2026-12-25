package co.edu.konradlorenz.kapp.lostandfound.web.dto;

/** A place by the map's codes, with their names for the screen, as the map gave them when the object was handed in. */
public record PlaceDto(String buildingCode, String buildingName, String floorCode, String floorName,
                       String spaceCode, String spaceName) {
}
