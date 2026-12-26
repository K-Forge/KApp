package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.security.Maintenance;
import co.edu.konradlorenz.kapp.report.service.ReportMoves;
import co.edu.konradlorenz.kapp.report.web.dto.DismissRequest;
import co.edu.konradlorenz.kapp.report.web.dto.MaintenanceReportDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Size;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** What maintenance does with a report. {@code ROLE_MAINTENANCE} alone; an administrator is refused. */
@RestController
@RequestMapping("/api/damage-reports/maintenance")
@Maintenance
@Validated
public class MaintenanceController {

    private final ReportMoves moves;

    public MaintenanceController(ReportMoves moves) {
        this.moves = moves;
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
