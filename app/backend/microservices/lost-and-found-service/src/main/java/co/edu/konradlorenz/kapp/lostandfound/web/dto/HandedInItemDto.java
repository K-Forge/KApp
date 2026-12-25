package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

/** An object as the person who handed it in sees it: no description, nobody's e-mail. */
public record HandedInItemDto(String id, String status, String categoryCode, String categoryName, PlaceDto place,
                              String foundOn, Instant handedInAt) {
}
