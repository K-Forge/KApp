package co.edu.konradlorenz.kapp.report.repository;

import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import org.springframework.data.repository.Repository;

import java.util.Optional;

/** Reports are written and read; nothing here removes one. */
public interface ReportRepository extends Repository<StoredReport, String> {

    StoredReport insert(StoredReport report);

    Optional<StoredReport> findById(String id);

    boolean existsByOpenKey(String openKey);
}
