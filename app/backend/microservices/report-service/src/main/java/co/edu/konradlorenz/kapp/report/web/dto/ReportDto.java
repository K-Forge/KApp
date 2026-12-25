package co.edu.konradlorenz.kapp.report.web.dto;

import co.edu.konradlorenz.kapp.report.domain.ReportStatus;

/**
 * A report as a member sees it. {@code description} is null for everybody but the author while the report is
 * {@code REPORTED}, and {@code dismissalReason} is the author's alone. Nothing here says who reported.
 */
public record ReportDto(String id, ReportStatus status, String categoryCode, String categoryName, PlaceDto place,
                        String reportedOn, int affectedCount, boolean mine, boolean affectedByMe,
                        String description, String dismissalReason) {

    @Override
    public String toString() {
        return "ReportDto[id=" + id + ", status=" + status + "]";
    }
}
