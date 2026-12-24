package co.edu.konradlorenz.kapp.notification.web.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.util.UUID;

public record InternalNotificationRequest(
        @NotBlank @Size(max = 100) String idempotencyKey,
        @NotNull UUID userId,
        @NotBlank @Size(max = 50) @Pattern(regexp = "^[A-Z][A-Z0-9_]*$") String type,
        @NotBlank @Size(max = 80) String title,
        @NotBlank @Size(max = 240) String body,
        @NotNull @Valid TargetDto target) {
}
