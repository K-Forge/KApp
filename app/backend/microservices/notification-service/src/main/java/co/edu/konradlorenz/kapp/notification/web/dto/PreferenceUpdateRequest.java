package co.edu.konradlorenz.kapp.notification.web.dto;

import jakarta.validation.constraints.NotNull;

public record PreferenceUpdateRequest(@NotNull Boolean push) {
}
