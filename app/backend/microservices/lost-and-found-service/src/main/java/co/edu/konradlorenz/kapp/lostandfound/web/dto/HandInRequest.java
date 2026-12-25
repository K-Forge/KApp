package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.time.OffsetDateTime;

/** The hand-in form. {@code toString} says nothing: it holds a code and a description. */
public record HandInRequest(
        @NotBlank @Pattern(regexp = "^[A-HJ-KM-NP-Z2-9]{8}$", message = "must be a hand-in code") String handInCode,
        @NotBlank @Size(max = 30) String categoryCode,
        @NotBlank @Size(min = 5, max = 300) String description,
        @NotNull @Valid PlaceRequest place,
        @NotNull OffsetDateTime foundAt) {

    @Override
    public String toString() {
        return "HandInRequest[***]";
    }
}
