package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** The owner's words about the object, at least 10 characters once stripped (checked in the service). {@code toString} says nothing: it is what Reception compares. */
public record ClaimRequest(@NotBlank @Size(max = 500) String description) {

    @Override
    public String toString() {
        return "ClaimRequest[***]";
    }
}
