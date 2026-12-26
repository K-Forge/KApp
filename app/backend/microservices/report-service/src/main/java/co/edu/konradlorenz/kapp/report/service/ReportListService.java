package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredAffected;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import co.edu.konradlorenz.kapp.report.repository.ReportRepository;
import co.edu.konradlorenz.kapp.report.web.dto.PageDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.Date;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * What a member reads: the public list, their own list and one report. Only reads.
 *
 * <p>What is public is decided here, in the query, and not by trimming a result afterwards: a {@code DISMISSED} or
 * {@code WITHDRAWN} report is never fetched for somebody who did not send it, however it is asked for (by
 * {@code status}, by id or by a cursor). The text and the author are decided by {@link ReportViews}.
 */
@Service
public class ReportListService {

    /** What the public list shows when no {@code status} is asked for. */
    static final Set<ReportStatus> OPEN_BY_DEFAULT = EnumSet.of(ReportStatus.REPORTED, ReportStatus.VALIDATED,
            ReportStatus.IN_PROGRESS);

    /** The states a report can be read in by somebody who did not send it. */
    static final Set<ReportStatus> PUBLIC = EnumSet.of(ReportStatus.REPORTED, ReportStatus.VALIDATED,
            ReportStatus.IN_PROGRESS, ReportStatus.RESOLVED);

    private final MongoTemplate mongo;
    private final ReportRepository reports;

    public ReportListService(MongoTemplate mongo, ReportRepository reports) {
        this.mongo = mongo;
        this.reports = reports;
    }

    /** The public list, newest first, at or below the place asked. */
    public PageDto<ReportDto> publicList(String viewerId, String status, String categoryCode, String buildingCode,
                                         String floorCode, String spaceCode, int limit, String cursor) {
        Set<ReportStatus> states = status == null || status.isBlank() ? OPEN_BY_DEFAULT : Set.of(publicStatus(status));
        String category = checkedCategory(categoryCode);
        String building = clean(buildingCode);
        String floor = clean(floorCode);
        String space = clean(spaceCode);
        if (floor != null && building == null) {
            throw badFilter("floorCode", "needs buildingCode");
        }
        if (space != null && floor == null) {
            throw badFilter("spaceCode", "needs floorCode");
        }
        Criteria where = Criteria.where("status").in(states);
        where = and(where, "categoryCode", category);
        where = and(where, "buildingCode", building);
        where = and(where, "floorCode", floor);
        where = and(where, "spaceCode", space);
        String filters = "public|" + sorted(states) + "|" + n(category) + "|" + n(building) + "|" + n(floor) + "|"
                + n(space);
        return page(where, filters, limit, cursor, viewerId);
    }

    /** The caller's own reports in any state, newest first. */
    public PageDto<ReportDto> mine(String viewerId, String status, int limit, String cursor) {
        Criteria where = Criteria.where("reportedBy").is(viewerId);
        String filters = "mine|";
        if (status != null && !status.isBlank()) {
            ReportStatus only = parse(status);
            where = where.and("status").is(only);
            filters += only;
        }
        return page(where, filters, limit, cursor, viewerId);
    }

    /** One report: the caller's own in any state, anybody else's only while it is public. */
    public ReportDto get(String viewerId, String id) {
        StoredReport found = reports.findById(id)
                .filter(r -> r.reportedBy().equals(viewerId) || PUBLIC.contains(r.status()))
                .orElseThrow(() -> new ResourceNotFoundException("Report", id));
        return view(found, viewerId, affectedAmong(viewerId, List.of(found)), reasonsFor(viewerId, List.of(found)));
    }

    private PageDto<ReportDto> page(Criteria base, String rawFilters, int limit, String rawCursor, String viewerId) {
        // The cursor carries a fixed-size fingerprint of the filters, never the filters themselves.
        String filters = PageCursor.fingerprint(rawFilters);
        Criteria where = base;
        if (rawCursor != null && !rawCursor.isBlank()) {
            PageCursor cursor = PageCursor.decode(rawCursor, filters);
            Date at = Date.from(cursor.instant());
            where = new Criteria().andOperator(base, new Criteria().orOperator(
                    Criteria.where("reportedAt").lt(at),
                    Criteria.where("reportedAt").is(at).and("_id").lt(cursor.i())));
        }
        Query query = new Query(where).with(Sort.by(Sort.Order.desc("reportedAt"), Sort.Order.desc("_id")))
                .limit(limit + 1);
        List<StoredReport> found = mongo.find(query, StoredReport.class);
        boolean more = found.size() > limit;
        List<StoredReport> items = more ? found.subList(0, limit) : found;
        String next = null;
        if (more) {
            StoredReport last = items.get(items.size() - 1);
            next = PageCursor.of(last.reportedAt(), last.id(), filters).encode();
        }
        Set<String> joined = affectedAmong(viewerId, items);
        Map<String, String> reasons = reasonsFor(viewerId, items);
        return new PageDto<>(items.stream().map(r -> view(r, viewerId, joined, reasons)).toList(), next);
    }

    private static ReportDto view(StoredReport r, String viewerId, Set<String> joined, Map<String, String> reasons) {
        return ReportViews.forMember(r, viewerId, joined.contains(r.id()), reasons.get(r.id()));
    }

    /** The reason a dismissed report of the viewer's was dismissed for: theirs alone, read from the history. */
    private Map<String, String> reasonsFor(String viewerId, List<StoredReport> found) {
        List<String> dismissed = found.stream()
                .filter(r -> r.status() == ReportStatus.DISMISSED && r.reportedBy().equals(viewerId))
                .map(StoredReport::id).toList();
        if (dismissed.isEmpty()) {
            return Map.of();
        }
        Map<String, String> reasons = new java.util.HashMap<>();
        mongo.find(new Query(Criteria.where("reportId").in(dismissed).and("type").is(EventType.DISMISSED)),
                StoredReportEvent.class).forEach(e -> reasons.put(e.reportId(), e.reason()));
        return reasons;
    }

    /** Which of these reports the viewer has joined: one query by id for the whole page. */
    private Set<String> affectedAmong(String viewerId, List<StoredReport> found) {
        if (found.isEmpty()) {
            return Set.of();
        }
        List<String> ids = found.stream().map(r -> StoredAffected.idOf(r.id(), viewerId)).toList();
        return mongo.find(new Query(Criteria.where("_id").in(ids)), StoredAffected.class).stream()
                .map(StoredAffected::reportId).collect(java.util.stream.Collectors.toSet());
    }

    private static ReportStatus publicStatus(String raw) {
        ReportStatus status = parse(raw);
        if (!PUBLIC.contains(status)) {
            throw badFilter("status", "not a public state");
        }
        return status;
    }

    static ReportStatus parse(String raw) {
        try {
            return ReportStatus.valueOf(raw.strip());
        } catch (IllegalArgumentException e) {
            throw badFilter("status", "not a state of a report");
        }
    }

    static Criteria and(Criteria where, String field, String value) {
        return value == null ? where : where.and(field).is(value);
    }

    /** A category filter is one of the categories, or a 400: an unknown one is a typo, not an empty list. */
    static String checkedCategory(String raw) {
        String code = clean(raw);
        if (code != null && Category.byCode(code).isEmpty()) {
            throw badFilter("categoryCode", "is not one of the categories");
        }
        return code;
    }

    static String clean(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }

    static String n(String value) {
        return value == null ? "" : value;
    }

    private static String sorted(Set<ReportStatus> states) {
        return states.stream().sorted().map(ReportStatus::name).reduce((a, b) -> a + "," + b).orElse("");
    }

    static BusinessRuleException badFilter(String field, String problem) {
        return new BusinessRuleException("El filtro no es válido.",
                List.of(new ApiError.FieldIssue(field, problem)));
    }
}
