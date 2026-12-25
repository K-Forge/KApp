package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.report.security.Member;
import co.edu.konradlorenz.kapp.report.service.ReportListService;
import co.edu.konradlorenz.kapp.report.service.ReportService;
import co.edu.konradlorenz.kapp.report.web.dto.CreateReportRequest;
import co.edu.konradlorenz.kapp.report.web.dto.PageDto;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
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

    private final ReportService reports;
    private final ReportListService lists;

    public ReportsController(ReportService reports, ReportListService lists) {
        this.reports = reports;
        this.lists = lists;
    }

    @GetMapping("/reports")
    public PageDto<ReportDto> list(@RequestParam(required = false) @Size(max = 20) String status,
                                   @RequestParam(required = false) @Size(max = 30) String categoryCode,
                                   @RequestParam(required = false) @Size(max = 20) String buildingCode,
                                   @RequestParam(required = false) @Size(max = 20) String floorCode,
                                   @RequestParam(required = false) @Size(max = 40) String spaceCode,
                                   @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                   @RequestParam(required = false) @Size(max = 200) String cursor) {
        return lists.publicList(CurrentUser.id(), status, categoryCode, buildingCode, floorCode, spaceCode, limit,
                cursor);
    }

    @GetMapping("/reports/{reportId}")
    public ReportDto get(@PathVariable @Size(max = 64) String reportId) {
        return lists.get(CurrentUser.id(), reportId);
    }

    @GetMapping("/me/reports")
    public PageDto<ReportDto> mine(@RequestParam(required = false) @Size(max = 20) String status,
                                   @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                   @RequestParam(required = false) @Size(max = 200) String cursor) {
        return lists.mine(CurrentUser.id(), status, limit, cursor);
    }

    @PostMapping("/reports")
    @ResponseStatus(HttpStatus.CREATED)
    public ReportDto create(@Valid @RequestBody CreateReportRequest form) {
        return reports.create(form);
    }
}
