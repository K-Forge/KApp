package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.security.Maintenance;
import co.edu.konradlorenz.kapp.report.service.MaintenanceReadService;
import co.edu.konradlorenz.kapp.report.service.ReportMoves;
import co.edu.konradlorenz.kapp.report.web.dto.DismissRequest;
import co.edu.konradlorenz.kapp.report.web.dto.HistoryDto;
import co.edu.konradlorenz.kapp.report.web.dto.MaintenanceReportDto;
import co.edu.konradlorenz.kapp.report.web.dto.PageDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** What maintenance does with a report. {@code ROLE_MAINTENANCE} alone; an administrator is refused. */
@RestController
@RequestMapping("/api/damage-reports/maintenance")
@Maintenance
@Validated
public class MaintenanceController {

    private final ReportMoves moves;
    private final MaintenanceReadService reads;

    public MaintenanceController(ReportMoves moves, MaintenanceReadService reads) {
        this.moves = moves;
        this.reads = reads;
    }

    @GetMapping("/reports")
    public PageDto<MaintenanceReportDto> list(
            @RequestParam(required = false) @Size(max = 20) @Pattern(regexp = FilterShapes.STATE) String status,
            @RequestParam(required = false) @Size(max = 30) @Pattern(regexp = FilterShapes.CATEGORY) String categoryCode,
            @RequestParam(required = false) @Size(max = 20) @Pattern(regexp = FilterShapes.CODE) String buildingCode,
            @RequestParam(required = false) @Size(max = 20) @Pattern(regexp = FilterShapes.CODE) String floorCode,
            @RequestParam(required = false) @Size(max = 40) @Pattern(regexp = FilterShapes.CODE) String spaceCode,
            @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
            @RequestParam(required = false) @Size(max = 200) @Pattern(regexp = FilterShapes.CURSOR) String cursor) {
        return reads.list(status, categoryCode, buildingCode, floorCode, spaceCode, limit, cursor);
    }

    @GetMapping("/reports/{reportId}")
    public MaintenanceReportDto get(@PathVariable @Size(max = 64) String reportId) {
        return reads.get(reportId);
    }

    @GetMapping("/reports/{reportId}/history")
    public HistoryDto history(@PathVariable @Size(max = 64) String reportId) {
        return reads.history(reportId);
    }

    @PostMapping("/reports/{reportId}/validate")
    public MaintenanceReportDto validate(@PathVariable @Size(max = 64) String reportId) {
        return moves.validate(reportId);
    }

    @PostMapping("/reports/{reportId}/start")
    public MaintenanceReportDto start(@PathVariable @Size(max = 64) String reportId) {
        return moves.start(reportId);
    }

    @PostMapping("/reports/{reportId}/resolve")
    public MaintenanceReportDto resolve(@PathVariable @Size(max = 64) String reportId) {
        return moves.resolve(reportId);
    }

    @PostMapping("/reports/{reportId}/dismiss")
    public MaintenanceReportDto dismiss(@PathVariable @Size(max = 64) String reportId,
                                        @Valid @RequestBody DismissRequest form) {
        return moves.dismiss(reportId, form.reason());
    }
}
