package co.edu.konradlorenz.kapp.lostandfound.web.dto;

/** An object as any member sees it in the list: its category, its place and its day, and nothing else. */
public record PublicItemDto(String id, String categoryCode, String categoryName, PlaceDto place, String foundOn) {
}
