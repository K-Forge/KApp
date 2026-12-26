package co.edu.konradlorenz.kapp.report.web.dto;

import co.edu.konradlorenz.kapp.report.domain.EventType;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;

import java.time.Instant;
import java.util.List;

/** A report's history as maintenance reads it, oldest first. Nobody else reads it. */
public record HistoryDto(String reportId, List<Event> events) {

    public record Event(String id, EventType type, Instant at, String actorId, ReportStatus fromStatus,
                        ReportStatus toStatus, String reason) {

        @Override
        public String toString() {
            return "Event[id=" + id + ", type=" + type + "]";
        }
    }
}
