package co.edu.konradlorenz.kapp.lostandfound.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A claim. {@code description} is what the owner wrote: only its author and Reception read it, and {@code rejectionReason} (why Reception said no) only Reception. {@code attempt}
 * (1 or 2) numbers the claims one person sent on one object, and {@code slot} (1 to 3) the open ones of one person; a
 * unique index on each is what makes the limits hold when two requests arrive together, and {@code slot} is
 * <em>removed</em> when the claim becomes final.
 */
@Document("claims")
public record StoredClaim(
        @Id String id,
        String itemId,
        String claimantId,
        String claimantEmail,
        String description,
        ClaimStatus status,
        int attempt,
        Integer slot,
        Instant createdAt,
        Instant updatedAt,
        String rejectionReason) {

    @Override
    public String toString() {
        // Never the description, nor the e-mail.
        return "StoredClaim[id=" + id + ", status=" + status + "]";
    }
}
