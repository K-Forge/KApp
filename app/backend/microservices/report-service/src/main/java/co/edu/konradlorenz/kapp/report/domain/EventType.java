package co.edu.konradlorenz.kapp.report.domain;

/** What happened to a report. A move of its state, nothing else: joining and leaving are counted, not recorded. */
public enum EventType {
    REPORTED, VALIDATED, STARTED, RESOLVED, DISMISSED, WITHDRAWN
}
