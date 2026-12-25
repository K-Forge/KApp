package co.edu.konradlorenz.kapp.report.web.dto;

/** Where a report stands for the caller after joining or leaving: how many are affected, and whether they are. */
public record AffectedDto(String reportId, int affectedCount, boolean affectedByMe) {
}
