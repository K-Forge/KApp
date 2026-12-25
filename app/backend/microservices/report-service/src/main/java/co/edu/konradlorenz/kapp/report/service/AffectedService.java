package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ConflictException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.report.domain.AffectedChange;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredAffected;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.web.dto.AffectedDto;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * "This also affects me", and taking oneself off. Both are idempotent, and the count of a report is always the
 * author plus the distinct people on it.
 *
 * <p>Two things are kept by the database, not by a read made first:
 * <ul>
 *   <li><b>Once per person.</b> The affected document's id is report and person together, and it is written with an
 *       upsert: asking twice finds it already there and changes nothing.</li>
 *   <li><b>A final report is frozen, and a withdrawal sees everybody who joined.</b> Joining or leaving also writes
 *       the report's own document, conditioned on its state being open, in the same transaction. A move of the
 *       report (resolve, withdraw) writes that same document, so MongoDB aborts whichever comes second and
 *       {@link TransactionRunner} runs it again against what the first left.</li>
 * </ul>
 * The 60 changes an hour are counted inside the same transaction, after touching the person's own quota document,
 * so two requests of one person are settled one after the other. A repeat that changes nothing is not a change.
 */
@Service
public class AffectedService {

    static final int MAX_CHANGES_PER_HOUR = 60;
    /** A popular damage has many people writing one document; this operation is worth more tries than the rest. */
    static final int ATTEMPTS = 20;
    static final Duration WINDOW = Duration.ofHours(1);

    private final MongoTemplate mongo;
    private final TransactionRunner transaction;
    private final Clock clock;

    public AffectedService(MongoTemplate mongo, TransactionRunner transaction, Clock reportClock) {
        this.mongo = mongo;
        this.transaction = transaction;
        this.clock = reportClock;
    }

    public AffectedDto join(String reportId) {
        return change(reportId, true);
    }

    public AffectedDto leave(String reportId) {
        return change(reportId, false);
    }

    private AffectedDto change(String reportId, boolean joining) {
        String userId = CurrentUser.id();
        String changeId = UUID.randomUUID().toString(); // drawn once: the work below may run again
        return transaction.run(() -> {
            Instant now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
            StoredReport report = mongo.findById(reportId, StoredReport.class);
            if (report == null || (!report.reportedBy().equals(userId) && !ReportListService.PUBLIC.contains(report.status()))) {
                throw new ResourceNotFoundException("Report", reportId);
            }
            if (report.reportedBy().equals(userId)) {
                throw new ConflictException("Tu reporte ya cuenta contigo.");
            }
            if (!report.status().isOpen()) {
                throw frozen();
            }
            String id = StoredAffected.idOf(reportId, userId);
            boolean changed = joining
                    ? mongo.upsert(query(where("_id").is(id)), new Update().setOnInsert("reportId", reportId)
                            .setOnInsert("userId", userId).setOnInsert("at", now), StoredAffected.class)
                            .getUpsertedId() != null
                    : mongo.remove(query(where("_id").is(id)), StoredAffected.class).getDeletedCount() > 0;
            if (!changed) {
                return new AffectedDto(reportId, report.affectedCount(), joining);
            }
            // The report's own document is the one every person on it writes, so it is written first among the
            // shared ones: a collision then costs one write of this person's own, not the whole transaction.
            StoredReport updated = mongo.findAndModify(
                    query(where("_id").is(reportId).and("status").in(ReportStatus.OPEN)),
                    new Update().inc("affectedCount", joining ? 1 : -1),
                    FindAndModifyOptions.options().returnNew(true), StoredReport.class);
            if (updated == null) {
                throw frozen(); // it closed after it was read: the rollback takes the change back
            }
            refuseTheSixtyFirstInAnHour(userId, now);
            mongo.insert(new AffectedChange(changeId, userId, now));
            return new AffectedDto(reportId, updated.affectedCount(), joining);
        }, ATTEMPTS);
    }

    /** Touching the person's quota document first is what makes two requests of one person queue up. */
    private void refuseTheSixtyFirstInAnHour(String userId, Instant now) {
        mongo.upsert(query(where("_id").is(userId)), new Update().setOnInsert("open", 0).set("changedAt", now),
                "reportQuota");
        List<AffectedChange> recent = mongo.find(query(where("userId").is(userId).and("at").gt(now.minus(WINDOW)))
                .with(org.springframework.data.domain.Sort.by("at").ascending()), AffectedChange.class);
        if (recent.size() >= MAX_CHANGES_PER_HOUR) {
            Instant freeAt = recent.get(recent.size() - MAX_CHANGES_PER_HOUR).at().plus(WINDOW);
            long seconds = Math.max(1, Duration.between(now, freeAt).plusMillis(999).toSeconds());
            throw new TooManyRequestsException("Has hecho muchos cambios. Vuelve a intentarlo más tarde.", seconds);
        }
    }

    private static ConflictException frozen() {
        return new ConflictException("Este reporte ya se cerró y su cuenta no cambia.");
    }
}
