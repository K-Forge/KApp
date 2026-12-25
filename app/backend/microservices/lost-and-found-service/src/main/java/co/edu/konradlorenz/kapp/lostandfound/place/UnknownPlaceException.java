package co.edu.konradlorenz.kapp.lostandfound.place;

/** The map does not know a code of the place; {@code field} says which, as the form names it. */
public class UnknownPlaceException extends RuntimeException {

    private final String field;

    public UnknownPlaceException(String field, String message) {
        super(message);
        this.field = field;
    }

    public String field() {
        return field;
    }
}
