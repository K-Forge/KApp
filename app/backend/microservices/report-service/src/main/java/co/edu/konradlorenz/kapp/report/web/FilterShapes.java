package co.edu.konradlorenz.kapp.report.web;

/** The shape of each list filter. They go into the cursor's fingerprint and the query, so nothing else gets in. */
final class FilterShapes {

    static final String STATE = "^[A-Z_]*$";
    static final String CATEGORY = "^[A-Z_]*$";
    static final String CODE = "^$|^[A-Za-z0-9][A-Za-z0-9-]*$";
    static final String CURSOR = "^[A-Za-z0-9_-]*$";

    private FilterShapes() {
    }
}
