package co.edu.konradlorenz.kapp.report.web.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** The form. {@code toString} says nothing: it holds the text a person wrote, which can name people. */
public record CreateReportRequest(
        @NotBlank @Size(max = 30) String categoryCode,
        @NotNull @Size(max = 2000) String description,
        @NotNull @Valid PlaceRequest place) {

    @Override
    public String toString() {
        return "CreateReportRequest[***]";
    }
}
