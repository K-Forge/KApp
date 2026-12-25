package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** The owner's words about the object. {@code toString} says nothing: it is what Reception compares. */
public record ClaimRequest(@NotBlank @Size(min = 10, max = 500) String description) {

    @Override
    public String toString() {
        return "ClaimRequest[***]";
    }
}
