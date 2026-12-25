package co.edu.konradlorenz.kapp.lostandfound.domain;

/** Where a claim stands. {@code REJECTED}, {@code CANCELLED} and {@code COMPLETED} are final. */
public enum ClaimStatus {
    PENDING,
    CONFIRMED,
    REJECTED,
    CANCELLED,
    COMPLETED;

    /** A claim that still counts against the three a person may have open. */
    public boolean isOpen() {
        return this == PENDING || this == CONFIRMED;
    }
}
