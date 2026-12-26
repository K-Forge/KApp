package co.edu.konradlorenz.kapp.report.web.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Why a report is dismissed. Its author reads it, so it says what to do. */
public record DismissRequest(@NotNull @Size(max = 600) String reason) {

    @Override
    public String toString() {
        return "DismissRequest[]";
    }
}
