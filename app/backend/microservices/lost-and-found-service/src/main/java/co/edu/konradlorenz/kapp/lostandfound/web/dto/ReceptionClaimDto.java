package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

/** A claim as Reception sees it: both descriptions side by side and the owner's account. Never for a member. */
public record ReceptionClaimDto(String id, String status, String claimDescription, String claimantId,
                                String claimantEmail, ReceptionItemDto item, String rejectionReason,
                                Instant createdAt, Instant updatedAt) {

    @Override
    public String toString() {
        return "ReceptionClaimDto[id=" + id + ", status=" + status + "]";
    }
}
