package co.edu.konradlorenz.kapp.report.web.dto;

/** A place on the map with the names for the screen. Floor and space are null when none was given. */
public record PlaceDto(String buildingCode, String buildingName, String floorCode, String floorName,
                       String spaceCode, String spaceName) {
}
