package co.edu.konradlorenz.kapp.notification.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Where a tap on the notification leads: a screen and, when it needs one, the thing to open. */
public record TargetDto(
        @NotBlank @Size(max = 50) @Pattern(regexp = "^[A-Z][A-Z0-9_]*$") String kind,
        @Size(max = 100) String id) {
}
