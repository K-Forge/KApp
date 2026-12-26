package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.report.security.Member;
import co.edu.konradlorenz.kapp.report.service.AffectedService;
import co.edu.konradlorenz.kapp.report.service.ReportListService;
import co.edu.konradlorenz.kapp.report.service.ReportMoves;
import co.edu.konradlorenz.kapp.report.service.ReportService;
import co.edu.konradlorenz.kapp.report.web.dto.AffectedDto;
import co.edu.konradlorenz.kapp.report.web.dto.CreateReportRequest;
import co.edu.konradlorenz.kapp.report.web.dto.PageDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/damage-reports")
@Member
@Validated
public class ReportsController {

    // The shape of each filter. The filters go into the cursor's fingerprint and the query, so nothing else gets in.
    private static final String STATE = "^[A-Z_]*$";
    private static final String CATEGORY = "^[A-Z_]*$";
    private static final String CODE = "^$|^[A-Za-z0-9][A-Za-z0-9-]*$";
    private static final String CURSOR = "^[A-Za-z0-9_-]*$";

    private final ReportService reports;
    private final ReportListService lists;
    private final AffectedService affected;
    private final ReportMoves moves;

    public ReportsController(ReportService reports, ReportListService lists, AffectedService affected,
                             ReportMoves moves) {
        this.reports = reports;
        this.lists = lists;
        this.affected = affected;
        this.moves = moves;
    }

    @GetMapping("/reports")
    public PageDto<ReportDto> list(@RequestParam(required = false) @Size(max = 20) @Pattern(regexp = STATE) String status,
                                   @RequestParam(required = false) @Size(max = 30) @Pattern(regexp = CATEGORY) String categoryCode,
                                   @RequestParam(required = false) @Size(max = 20) @Pattern(regexp = CODE) String buildingCode,
                                   @RequestParam(required = false) @Size(max = 20) @Pattern(regexp = CODE) String floorCode,
                                   @RequestParam(required = false) @Size(max = 40) @Pattern(regexp = CODE) String spaceCode,
                                   @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                   @RequestParam(required = false) @Size(max = 200) @Pattern(regexp = CURSOR) String cursor) {
        return lists.publicList(CurrentUser.id(), status, categoryCode, buildingCode, floorCode, spaceCode, limit,
                cursor);
    }

    @GetMapping("/reports/{reportId}")
    public ReportDto get(@PathVariable @Size(max = 64) String reportId) {
        return lists.get(CurrentUser.id(), reportId);
    }

    @GetMapping("/me/reports")
    public PageDto<ReportDto> mine(@RequestParam(required = false) @Size(max = 20) @Pattern(regexp = STATE) String status,
                                   @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                   @RequestParam(required = false) @Size(max = 200) @Pattern(regexp = CURSOR) String cursor) {
        return lists.mine(CurrentUser.id(), status, limit, cursor);
    }

    @PostMapping("/reports")
    @ResponseStatus(HttpStatus.CREATED)
    public ReportDto create(@Valid @RequestBody CreateReportRequest form) {
        return reports.create(form);
    }

    @PutMapping("/reports/{reportId}/affected")
    public AffectedDto addMyself(@PathVariable @Size(max = 64) String reportId) {
        return affected.join(reportId);
    }

    @DeleteMapping("/reports/{reportId}/affected")
    public AffectedDto removeMyself(@PathVariable @Size(max = 64) String reportId) {
        return affected.leave(reportId);
    }

    @PostMapping("/reports/{reportId}/withdraw")
    public ReportDto withdraw(@PathVariable @Size(max = 64) String reportId) {
        return moves.withdraw(reportId);
    }
}
