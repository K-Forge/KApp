package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

/** The code the owner shows at the desk. {@code toString} says nothing: it is a live code. */
public record DeliveryRequest(
        @NotBlank @Pattern(regexp = "^[A-HJ-KM-NP-Z2-9]{8}$", message = "must be a delivery code") String code) {

    @Override
    public String toString() {
        return "DeliveryRequest[***]";
    }
}
