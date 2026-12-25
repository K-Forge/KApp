package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.security.Member;
import co.edu.konradlorenz.kapp.report.service.ReportService;
import co.edu.konradlorenz.kapp.report.web.dto.CreateReportRequest;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/damage-reports")
@Member
public class ReportsController {

    private final ReportService reports;

    public ReportsController(ReportService reports) {
        this.reports = reports;
    }

    @PostMapping("/reports")
    @ResponseStatus(HttpStatus.CREATED)
    public ReportDto create(@Valid @RequestBody CreateReportRequest form) {
        return reports.create(form);
    }
}
