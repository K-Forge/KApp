package co.edu.konradlorenz.kapp.report.domain;

import java.util.Set;

/** Where a report stands. The transitions are in the description of the contract. */
public enum ReportStatus {
    REPORTED, VALIDATED, IN_PROGRESS, RESOLVED, DISMISSED, WITHDRAWN;

    /** The states that count as open: a person's cap and the "same damage twice" rule are about these. */
    public static final Set<ReportStatus> OPEN = Set.of(REPORTED, VALIDATED, IN_PROGRESS);

    public boolean isOpen() {
        return OPEN.contains(this);
    }
}
