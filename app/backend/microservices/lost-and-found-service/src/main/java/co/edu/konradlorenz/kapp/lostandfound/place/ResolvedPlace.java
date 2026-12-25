package co.edu.konradlorenz.kapp.lostandfound.place;

/** A place the map confirmed, with the names for the screen. Floor and space are null when none was given. */
public record ResolvedPlace(String buildingCode, String buildingName, String floorCode, String floorName,
                            String spaceCode, String spaceName) {
}
