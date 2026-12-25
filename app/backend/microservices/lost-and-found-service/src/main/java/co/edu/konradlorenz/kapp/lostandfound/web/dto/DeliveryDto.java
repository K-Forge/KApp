package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

/** What Reception gets when a delivery closes: who receives the object and what to hand over. */
public record DeliveryDto(String message, String claimId, String claimantEmail, ReceptionItemDto item, Instant deliveredAt) {

    @Override
    public String toString() {
        return "DeliveryDto[claimId=" + claimId + "]";
    }
}
