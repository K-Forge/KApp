package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.web.dto.PlaceDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;

/**
 * The one place a stored report becomes what a member reads, so the rule of the text is written once: the text
 * goes to its author, and to everybody else only from {@code VALIDATED} on. The author's own e-mail is never here.
 */
final class ReportViews {

    private ReportViews() {
    }

    /** The report as {@code viewerId} sees it; {@code affectedByViewer} is whether they are on it. */
    static ReportDto forMember(StoredReport r, String viewerId, boolean affectedByViewer, String dismissalReason) {
        boolean mine = r.reportedBy().equals(viewerId);
        boolean textVisible = mine || r.status() != ReportStatus.REPORTED;
        return new ReportDto(r.id(), r.status(), r.categoryCode(), categoryName(r.categoryCode()),
                new PlaceDto(r.buildingCode(), r.buildingName(), r.floorCode(), r.floorName(), r.spaceCode(),
                        r.spaceName()),
                r.reportedOn(), r.affectedCount(), mine, mine || affectedByViewer,
                textVisible ? r.description() : null, mine ? dismissalReason : null);
    }

    private static String categoryName(String code) {
        return Category.byCode(code).map(Category::displayName).orElse(code);
    }
}
