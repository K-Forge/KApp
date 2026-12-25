package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

/** An object as Reception sees it: with its description, who handed it in and how many claims wait. Never for a member. */
public record ReceptionItemDto(String id, String status, String categoryCode, String categoryName, String description,
                               PlaceDto place, Instant foundAt, String handedInBy, String handedInByEmail,
                               Instant handedInAt, long pendingClaims) {

    @Override
    public String toString() {
        return "ReceptionItemDto[id=" + id + ", status=" + status + "]";
    }
}
