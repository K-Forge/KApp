package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.web.dto.PlaceDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;

import java.util.EnumSet;
import java.util.Set;

/**
 * The one place a stored report becomes what a member reads, so the rule of the text is written once: the text
 * goes to its author, and to everybody else only from {@code VALIDATED} on. The author's own e-mail is never here.
 */
final class ReportViews {

    /**
     * The states in which everybody may read the text: the ones a report reaches <em>after</em> maintenance validated
     * it. An explicit list, not "anything but REPORTED": {@code DISMISSED} and {@code WITHDRAWN} can come straight
     * from {@code REPORTED}, and a text dismissed for naming somebody is exactly the one that must stay hidden.
     */
    static final Set<ReportStatus> TEXT_PUBLIC = EnumSet.of(ReportStatus.VALIDATED, ReportStatus.IN_PROGRESS,
            ReportStatus.RESOLVED);

    private ReportViews() {
    }

    /** The report as {@code viewerId} sees it; {@code affectedByViewer} is whether they are on it. */
    static ReportDto forMember(StoredReport r, String viewerId, boolean affectedByViewer, String dismissalReason) {
        boolean mine = r.reportedBy().equals(viewerId);
        boolean textVisible = mine || TEXT_PUBLIC.contains(r.status());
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
