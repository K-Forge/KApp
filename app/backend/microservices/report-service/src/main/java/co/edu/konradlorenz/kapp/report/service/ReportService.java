package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.error.ConflictException;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import co.edu.konradlorenz.kapp.report.place.MapPort;
import co.edu.konradlorenz.kapp.report.place.ResolvedPlace;
import co.edu.konradlorenz.kapp.report.place.UnknownPlaceException;
import co.edu.konradlorenz.kapp.report.repository.ReportEventRepository;
import co.edu.konradlorenz.kapp.report.repository.ReportRepository;
import co.edu.konradlorenz.kapp.report.web.dto.CreateReportRequest;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * Sends a report: validates the whole form, asks the map about the place (and stores nothing if it cannot answer),
 * then writes the report, its first history event and the author's counters in one transaction.
 *
 * <p>The three limits of an account are kept by the database, not by a read made first: the cap of open reports by
 * {@link OpenReportQuota}'s conditional increment, the new reports of the last 24 hours by counting inside the same
 * transaction (which has already touched the quota document, so two requests of one person are settled one after
 * the other), and the same damage twice by the unique index on {@code openKey}. Nothing here logs the text or the
 * e-mail.
 */
@Service
public class ReportService {

    static final ZoneId CAMPUS = ZoneId.of("America/Bogota");
    static final int MAX_NEW_IN_WINDOW = 5;
    static final Duration WINDOW = Duration.ofHours(24);
    static final int MIN_TEXT = 10;
    static final int MAX_TEXT = 500;

    private final ReportRepository reports;
    private final ReportEventRepository events;
    private final OpenReportQuota quota;
    private final TransactionRunner transaction;
    private final MongoTemplate mongo;
    private final MapPort map;
    private final Clock clock;

    public ReportService(ReportRepository reports, ReportEventRepository events, OpenReportQuota quota,
                         TransactionRunner transaction, MongoTemplate mongo, MapPort map, Clock reportClock) {
        this.reports = reports;
        this.events = events;
        this.quota = quota;
        this.transaction = transaction;
        this.mongo = mongo;
        this.map = map;
        this.clock = reportClock;
    }

    public ReportDto create(CreateReportRequest form) {
        Instant now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        Category category = validate(form);
        // The map is asked before anything is stored: a place it does not know is a 400 and one it cannot answer
        // is a 503, and in neither case is a report kept with a place nobody checked.
        ResolvedPlace place = resolvePlace(form);

        // The ids are drawn once, here: the work below can run again if a conflict aborts its transaction, and a
        // second run must write the same report, not another.
        String userId = CurrentUser.id();
        String email = CurrentUser.email();
        String reportId = UUID.randomUUID().toString();
        String eventId = UUID.randomUUID().toString();
        String text = tidy(form.description());
        String openKey = String.join("|", userId, category.name(), place.buildingCode(), orDash(place.floorCode()),
                orDash(place.spaceCode()));

        StoredReport stored = transaction.run(() -> {
            quota.take(userId);
            refuseTheSixthInADay(userId, now);
            if (reports.existsByOpenKey(openKey)) {
                throw sameDamage();
            }
            StoredReport report = reports.insert(new StoredReport(reportId, category.name(), text,
                    place.buildingCode(), place.buildingName(), place.floorCode(), place.floorName(),
                    place.spaceCode(), place.spaceName(), now.atZone(CAMPUS).toLocalDate().toString(),
                    ReportStatus.REPORTED, userId, email, now, now, 1, openKey));
            events.insert(new StoredReportEvent(eventId, reportId, EventType.REPORTED, now, userId, null,
                    ReportStatus.REPORTED, null));
            return report;
        });
        return ReportViews.forMember(stored, userId, true, null);
    }

    /** The reports of the last 24 hours count whatever became of them. */
    private void refuseTheSixthInADay(String userId, Instant now) {
        var recent = query(where("reportedBy").is(userId).and("reportedAt").gt(now.minus(WINDOW)))
                .with(Sort.by("reportedAt").ascending());
        List<StoredReport> sent = mongo.find(recent, StoredReport.class);
        if (sent.size() >= MAX_NEW_IN_WINDOW) {
            // Free again when enough of the oldest have left the window to leave room for one.
            Instant freeAt = sent.get(sent.size() - MAX_NEW_IN_WINDOW).reportedAt().plus(WINDOW);
            long seconds = Math.max(1, Duration.between(now, freeAt).plusMillis(999).toSeconds());
            throw new TooManyRequestsException("Has enviado muchos reportes hoy. Vuelve a intentarlo más tarde.", seconds);
        }
    }

    /** Everything that can be wrong with the form, before the map is asked: a 400 stores nothing. */
    private Category validate(CreateReportRequest form) {
        List<ApiError.FieldIssue> issues = new ArrayList<>();
        Category category = Category.byCode(form.categoryCode()).orElse(null);
        if (category == null) {
            issues.add(new ApiError.FieldIssue("categoryCode", "is not one of the categories"));
        }
        String text = tidy(form.description());
        if (text.length() < MIN_TEXT || text.length() > MAX_TEXT) {
            issues.add(new ApiError.FieldIssue("description", "size must be between 10 and 500"));
        } else if (text.chars().anyMatch(Character::isISOControl)) {
            issues.add(new ApiError.FieldIssue("description", "must not contain control characters"));
        }
        if (blankToNull(form.place().floorCode()) == null && blankToNull(form.place().spaceCode()) != null) {
            issues.add(new ApiError.FieldIssue("place.spaceCode", "needs a floorCode"));
        }
        if (!issues.isEmpty()) {
            throw new BusinessRuleException("Revisa los datos del formulario.", issues);
        }
        return category;
    }

    private ResolvedPlace resolvePlace(CreateReportRequest form) {
        try {
            return map.resolve(form.place().buildingCode().strip(), blankToNull(form.place().floorCode()),
                    blankToNull(form.place().spaceCode()));
        } catch (UnknownPlaceException unknown) {
            throw new BusinessRuleException("Revisa el lugar del formulario.",
                    List.of(new ApiError.FieldIssue(unknown.field(), unknown.getMessage())));
        }
    }

    /**
     * A person typing on a phone presses Enter: line breaks and tabs become a space, and only then is the text
     * checked, so they are not a control character to refuse. Any other control character still is.
     */
    static String tidy(String text) {
        return text.replace("\r\n", " ").replace('\n', ' ').replace('\t', ' ').strip();
    }

    static ConflictException sameDamage() {
        return new ConflictException("Ya tienes un reporte abierto de esto en ese lugar.");
    }

    private static String orDash(String code) {
        return code == null ? "-" : code;
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
