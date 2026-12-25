package co.edu.konradlorenz.kapp.report.web.dto;

import co.edu.konradlorenz.kapp.report.domain.ReportStatus;

import java.time.Instant;

/**
 * A report as maintenance sees it: the text always, the reason of a dismissal and who sent it. Only maintenance's
 * routes return this; a member's never do.
 */
public record MaintenanceReportDto(String id, ReportStatus status, String categoryCode, String categoryName,
                                   PlaceDto place, String reportedOn, Instant reportedAt, Instant statusChangedAt,
                                   int affectedCount, String description, String dismissalReason,
                                   String reportedById, String reportedByEmail) {

    @Override
    public String toString() {
        return "MaintenanceReportDto[id=" + id + ", status=" + status + "]";
    }
}
