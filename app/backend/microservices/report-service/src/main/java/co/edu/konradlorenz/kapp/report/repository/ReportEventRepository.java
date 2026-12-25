package co.edu.konradlorenz.kapp.report.repository;

import co.edu.konradlorenz.kapp.report.domain.StoredReportEvent;
import org.springframework.data.repository.Repository;

import java.util.List;

/** The history only grows: it can be written and read, never changed or removed. */
public interface ReportEventRepository extends Repository<StoredReportEvent, String> {

    StoredReportEvent insert(StoredReportEvent event);

    List<StoredReportEvent> findByReportIdOrderByAtAscIdAsc(String reportId);
}
