package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import co.edu.konradlorenz.kapp.report.web.dto.HistoryDto;
import co.edu.konradlorenz.kapp.report.web.dto.MaintenanceReportDto;
import co.edu.konradlorenz.kapp.report.web.dto.PageDto;
import co.edu.konradlorenz.kapp.report.web.dto.PlaceDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.Comparator;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * What maintenance reads: every report with its text and who sent it, one report, and its history. Only reads, and
 * only reached through {@code @Maintenance}. Nothing here logs a text, a reason or an e-mail.
 */
@Service
public class MaintenanceReadService {

    private final MongoTemplate mongo;

    public MaintenanceReadService(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    /**
     * Every report in any state. The queue to validate ({@code status=REPORTED}) is oldest first; everything else
     * is newest first. The cursor carries a fingerprint of the filters and of the order.
     */
    public PageDto<MaintenanceReportDto> list(String status, String categoryCode, String buildingCode,
                                              String floorCode, String spaceCode, int limit, String rawCursor) {
        ReportStatus only = ReportListService.clean(status) == null ? null : ReportListService.parse(status);
        String category = ReportListService.checkedCategory(categoryCode);
        String building = ReportListService.clean(buildingCode);
        String floor = ReportListService.clean(floorCode);
        String space = ReportListService.clean(spaceCode);
        if (floor != null && building == null) {
            throw ReportListService.badFilter("floorCode", "needs buildingCode");
        }
        if (space != null && floor == null) {
            throw ReportListService.badFilter("spaceCode", "needs floorCode");
        }
        boolean oldestFirst = only == ReportStatus.REPORTED;
        Criteria base = new Criteria();
        if (only != null) {
            base = base.and("status").is(only);
        }
        base = ReportListService.and(base, "categoryCode", category);
        base = ReportListService.and(base, "buildingCode", building);
        base = ReportListService.and(base, "floorCode", floor);
        base = ReportListService.and(base, "spaceCode", space);
        String filters = PageCursor.fingerprint("maintenance|" + (only == null ? "" : only) + "|"
                + ReportListService.n(category) + "|" + ReportListService.n(building) + "|"
                + ReportListService.n(floor) + "|" + ReportListService.n(space));

        Criteria where = base;
        if (rawCursor != null && !rawCursor.isBlank()) {
            PageCursor cursor = PageCursor.decode(rawCursor, filters);
            Date at = Date.from(cursor.instant());
            Criteria after = oldestFirst
                    ? new Criteria().orOperator(Criteria.where("reportedAt").gt(at),
                            Criteria.where("reportedAt").is(at).and("_id").gt(cursor.i()))
                    : new Criteria().orOperator(Criteria.where("reportedAt").lt(at),
                            Criteria.where("reportedAt").is(at).and("_id").lt(cursor.i()));
            where = new Criteria().andOperator(base, after);
        }
        Sort sort = oldestFirst ? Sort.by(Sort.Order.asc("reportedAt"), Sort.Order.asc("_id"))
                : Sort.by(Sort.Order.desc("reportedAt"), Sort.Order.desc("_id"));
        List<StoredReport> found = mongo.find(new Query(where).with(sort).limit(limit + 1), StoredReport.class);
        boolean more = found.size() > limit;
        List<StoredReport> items = more ? found.subList(0, limit) : found;
        String next = null;
        if (more) {
            StoredReport last = items.get(items.size() - 1);
            next = PageCursor.of(last.reportedAt(), last.id(), filters).encode();
        }
        Map<String, String> reasons = reasonsOf(items);
        return new PageDto<>(items.stream().map(r -> view(r, reasons.get(r.id()))).toList(), next);
    }

    public MaintenanceReportDto get(String reportId) {
        StoredReport report = mongo.findById(reportId, StoredReport.class);
        if (report == null) {
            throw new ResourceNotFoundException("Report", reportId);
        }
        return view(report, reasonsOf(List.of(report)).get(reportId));
    }

    /**
     * The report's events oldest first. Two events can share a millisecond, so ties go by the order a report moves
     * through its life (reported, validated, started, then how it closed) and last by id: always the same order.
     */
    public HistoryDto history(String reportId) {
        if (!mongo.exists(new Query(Criteria.where("_id").is(reportId)), StoredReport.class)) {
            throw new ResourceNotFoundException("Report", reportId);
        }
        List<HistoryDto.Event> events = mongo
                .find(new Query(Criteria.where("reportId").is(reportId)), StoredReportEvent.class).stream()
                .sorted(Comparator.comparing(StoredReportEvent::at)
                        .thenComparing(e -> e.type().ordinal())
                        .thenComparing(StoredReportEvent::id))
                .map(e -> new HistoryDto.Event(e.id(), e.type(), e.at(), e.actorId(), e.fromStatus(), e.toStatus(),
                        e.reason()))
                .toList();
        return new HistoryDto(reportId, events);
    }

    /** The reasons of every dismissed report of a page, in one query for the whole page. */
    private Map<String, String> reasonsOf(List<StoredReport> page) {
        List<String> dismissed = page.stream().filter(r -> r.status() == ReportStatus.DISMISSED)
                .map(StoredReport::id).toList();
        if (dismissed.isEmpty()) {
            return Map.of();
        }
        Map<String, String> reasons = new HashMap<>();
        mongo.find(new Query(Criteria.where("reportId").in(dismissed).and("type").is(EventType.DISMISSED)),
                StoredReportEvent.class).forEach(e -> reasons.put(e.reportId(), e.reason()));
        return reasons;
    }

    private static MaintenanceReportDto view(StoredReport r, String reason) {
        return new MaintenanceReportDto(r.id(), r.status(), r.categoryCode(),
                Category.byCode(r.categoryCode()).map(Category::displayName).orElse(r.categoryCode()),
                new PlaceDto(r.buildingCode(), r.buildingName(), r.floorCode(), r.floorName(), r.spaceCode(),
                        r.spaceName()),
                r.reportedOn(), r.reportedAt(), r.statusChangedAt(), r.affectedCount(), r.description(), reason,
                r.reportedBy(), r.reportedByEmail());
    }
}
