package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

/** A claim as its owner sees it: its status and the object's public data. No description, no reason, no e-mail. */
public record MyClaimDto(String id, String status, PublicItemDto item, Instant createdAt, Instant updatedAt) {
}
