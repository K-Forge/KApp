package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Why Reception rejects or releases a claim: 5 to 300 characters once stripped (the length is checked in the service). */
public record ReasonRequest(@NotBlank @Size(max = 300) String reason) {

    @Override
    public String toString() {
        return "ReasonRequest[]";
    }
}
