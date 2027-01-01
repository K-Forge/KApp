package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.error.ConflictException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.OutboxMessage;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import co.edu.konradlorenz.kapp.report.notice.NotificationOutbox;
import co.edu.konradlorenz.kapp.report.notice.Notices;
import co.edu.konradlorenz.kapp.report.web.dto.MaintenanceReportDto;
import co.edu.konradlorenz.kapp.report.web.dto.PlaceDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.function.Consumer;

import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * Every move of a report that closes it: resolve, dismiss and withdraw. One method, one rule, so the five things a
 * closing must do are written once and happen together, in one transaction:
 * <ol>
 *   <li>the move itself, as a conditional update on the report's state (two moves at once: the second is a 409,
 *       never both);</li>
 *   <li>the report's {@code openKey} is removed, so the author may report that damage again;</li>
 *   <li>the author's count of open reports goes down by one, exactly once, because only the move that wins the
 *       conditional update gets here;</li>
 *   <li>the move is appended to the report's history;</li>
 *   <li>the count of people affected stops: joining and leaving write the same document of the report, so a join
 *       that raced with this move is aborted and retried against the closed report: a {@code 409} if it was resolved, and
 *       a {@code 404} if it was withdrawn or dismissed, which nobody but its author can see.</li>
 * </ol>
 * The notice the move owes its author is saved in that same transaction.
 * Nothing here logs a text, a reason or an e-mail.
 */
@Service
public class ReportMoves {

    static final int POINTS_FOR_A_VALIDATED_REPORT = 10;
    static final int MIN_REASON = 10;
    static final int MAX_REASON = 300;

    private final MongoTemplate mongo;
    private final TransactionRunner transaction;
    private final Clock clock;
    private final NotificationOutbox notices;

    public ReportMoves(MongoTemplate mongo, TransactionRunner transaction, Clock reportClock,
                       NotificationOutbox notices) {
        this.notices = notices;
        this.mongo = mongo;
        this.transaction = transaction;
        this.clock = reportClock;
    }

    /** What one move is. Closing is a different thing from moving: only a closing frees the key and the place. */
    private record Move(Set<ReportStatus> from, ReportStatus to, EventType type, String reason,
                        String notTheAuthorMessage, String onlyAuthor, boolean closing, Consumer<StoredReport> alsoWrite) {

        static Move closing(Set<ReportStatus> from, ReportStatus to, EventType type) {
            return new Move(from, to, type, null, null, null, true, r -> { });
        }

        Move withReason(String why) {
            return new Move(from, to, type, why, notTheAuthorMessage, onlyAuthor, closing, alsoWrite);
        }

        Move notTheAuthor(String message) {
            return new Move(from, to, type, reason, message, onlyAuthor, closing, alsoWrite);
        }

        Move onlyAuthor(String author) {
            return new Move(from, to, type, reason, notTheAuthorMessage, author, closing, alsoWrite);
        }
    }

    /** Maintenance, never the author: {@code REPORTED} to {@code VALIDATED}, which earns its author their points. */
    public MaintenanceReportDto validate(String reportId) {
        Move validate = new Move(EnumSet.of(ReportStatus.REPORTED), ReportStatus.VALIDATED, EventType.VALIDATED, null,
                "No puedes validar un reporte que enviaste tú.", null, false,
                r -> mongo.insert(OutboxMessage.validated(r.id(), r.reportedBy(), POINTS_FOR_A_VALIDATED_REPORT,
                        r.statusChangedAt())));
        return forMaintenance(move(reportId, CurrentUser.id(), validate), null);
    }

    /** Maintenance: {@code VALIDATED} to {@code IN_PROGRESS}. The report stays open. */
    public MaintenanceReportDto start(String reportId) {
        Move start = new Move(EnumSet.of(ReportStatus.VALIDATED), ReportStatus.IN_PROGRESS, EventType.STARTED, null,
                null, null, false, r -> { });
        return forMaintenance(move(reportId, CurrentUser.id(), start), null);
    }

    /** Maintenance: {@code VALIDATED} or {@code IN_PROGRESS} to {@code RESOLVED}. */
    public MaintenanceReportDto resolve(String reportId) {
        return forMaintenance(move(reportId, CurrentUser.id(), Move.closing(
                EnumSet.of(ReportStatus.VALIDATED, ReportStatus.IN_PROGRESS), ReportStatus.RESOLVED,
                EventType.RESOLVED)), null);
    }

    /** Maintenance, never the author: an open report to {@code DISMISSED}, with a reason its author reads. */
    public MaintenanceReportDto dismiss(String reportId, String rawReason) {
        String reason = checkedReason(rawReason);
        Move dismiss = Move.closing(ReportStatus.OPEN, ReportStatus.DISMISSED, EventType.DISMISSED).withReason(reason)
                .notTheAuthor("No puedes descartar un reporte que enviaste tú.");
        return forMaintenance(move(reportId, CurrentUser.id(), dismiss), reason);
    }

    /** The author alone, while it is {@code REPORTED} and nobody else joined. */
    public ReportDto withdraw(String reportId) {
        String actor = CurrentUser.id();
        StoredReport moved = move(reportId, actor, Move.closing(EnumSet.of(ReportStatus.REPORTED),
                ReportStatus.WITHDRAWN, EventType.WITHDRAWN).onlyAuthor(actor));
        return ReportViews.forMember(moved, actor, true, null);
    }

    /**
     * One move in one transaction. A move that {@linkplain Move#closing closes} also removes the report's
     * {@code openKey} and gives back one of its author's open places, once: only the move that wins the conditional
     * update gets that far. A move that does not close touches neither.
     */
    private StoredReport move(String reportId, String actor, Move m) {
        String eventId = UUID.randomUUID().toString(); // drawn once: the work below may run again
        return transaction.run(() -> {
            Instant now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
            StoredReport report = mongo.findById(reportId, StoredReport.class);
            if (report == null || (m.onlyAuthor() != null && !report.reportedBy().equals(m.onlyAuthor()))) {
                throw new ResourceNotFoundException("Report", reportId);
            }
            if (m.notTheAuthorMessage() != null && report.reportedBy().equals(actor)) {
                throw new ConflictException(m.notTheAuthorMessage());
            }
            if (!m.from().contains(report.status())) {
                throw wrongState();
            }
            Criteria where = where("_id").is(reportId).and("status").in(m.from());
            if (m.onlyAuthor() != null) {
                where = where.and("affectedCount").is(1); // nobody else has joined
            }
            Update update = new Update().set("status", m.to()).set("statusChangedAt", now);
            if (m.closing()) {
                update.unset("openKey");
            }
            StoredReport moved = mongo.findAndModify(query(where), update,
                    FindAndModifyOptions.options().returnNew(true), StoredReport.class);
            if (moved == null) {
                // Joined or moved between the read and the write: the report is no longer what this move needs.
                throw m.onlyAuthor() != null && report.status() == ReportStatus.REPORTED
                        ? new ConflictException("Otras personas ya se sumaron a este reporte. Pide a mantenimiento que lo descarte.")
                        : wrongState();
            }
            if (m.closing()) {
                mongo.updateFirst(query(where("_id").is(report.reportedBy()).and("open").gt(0)),
                        new Update().inc("open", -1), "reportQuota");
            }
            mongo.insert(new StoredReportEvent(eventId, reportId, m.type(), now, actor, report.status(), m.to(),
                    m.reason()));
            m.alsoWrite().accept(moved);
            Notices.forMove(m.type(), moved)
                    .ifPresent(notice -> notices.add(eventId, moved.reportedBy(), notice));
            return moved;
        }, AffectedService.ATTEMPTS);
    }

    private static MaintenanceReportDto forMaintenance(StoredReport r, String reason) {
        return new MaintenanceReportDto(r.id(), r.status(), r.categoryCode(),
                Category.byCode(r.categoryCode()).map(Category::displayName).orElse(r.categoryCode()),
                new PlaceDto(r.buildingCode(), r.buildingName(), r.floorCode(), r.floorName(), r.spaceCode(),
                        r.spaceName()),
                r.reportedOn(), r.reportedAt(), r.statusChangedAt(), r.affectedCount(), r.description(), reason,
                r.reportedBy(), r.reportedByEmail());
    }

    private static String checkedReason(String raw) {
        String reason = raw == null ? "" : ReportService.tidy(raw);
        if (reason.length() < MIN_REASON || reason.length() > MAX_REASON) {
            throw new BusinessRuleException("Revisa el motivo.",
                    List.of(new ApiError.FieldIssue("reason", "size must be between 10 and 300")));
        }
        if (reason.chars().anyMatch(Character::isISOControl)) {
            throw new BusinessRuleException("Revisa el motivo.",
                    List.of(new ApiError.FieldIssue("reason", "must not contain control characters")));
        }
        return reason;
    }

    private static ConflictException wrongState() {
        return new ConflictException("El reporte no está en un estado que permita este cambio.");
    }
}
