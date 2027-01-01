package co.edu.konradlorenz.kapp.report.notice;

import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;

import java.util.Objects;
import java.util.Optional;
import java.util.stream.Collectors;
import java.util.stream.Stream;

/**
 * Every text a person can be sent, in one place and in «tú». They show on a locked phone, so a notice carries the
 * report's category and place and <b>never</b> what the person wrote, the reason of a dismissal or who decided.
 */
public final class Notices {

    /** The notification contract's limit on a body. */
    static final int MAX_BODY = 240;

    private static final String SEE_THE_REASON = " Abre la aplicación para ver el motivo.";

    private Notices() {
    }

    /** What the author is told after a move of maintenance; nothing for the author's own moves. */
    public static Optional<Notice> forMove(EventType type, StoredReport report) {
        return Optional.ofNullable(switch (type) {
            case VALIDATED -> notice("REPORT_VALIDATED", "Tu reporte fue validado", report, "");
            case STARTED -> notice("REPORT_STARTED", "Tu reporte está en proceso", report, "");
            case RESOLVED -> notice("REPORT_RESOLVED", "Tu reporte fue resuelto", report, "");
            case DISMISSED -> notice("REPORT_DISMISSED", "Tu reporte fue descartado", report, SEE_THE_REASON);
            default -> null;
        });
    }

    private static Notice notice(String type, String title, StoredReport report, String after) {
        String category = Category.byCode(report.categoryCode()).map(Category::displayName).orElse("Daño");
        String place = Stream.of(report.buildingName(), report.floorName(), report.spaceName())
                .filter(Objects::nonNull)
                .collect(Collectors.joining(", "));
        String what = category + " en " + place;
        int room = MAX_BODY - after.length() - 1; // the period
        if (what.length() > room) {
            what = what.substring(0, room - 1) + "…";
        }
        return new Notice(type, title, what + "." + after, "REPORT", report.id());
    }
}
