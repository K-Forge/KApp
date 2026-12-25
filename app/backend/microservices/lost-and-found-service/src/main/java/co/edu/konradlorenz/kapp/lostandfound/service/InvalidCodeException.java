package co.edu.konradlorenz.kapp.lostandfound.service;

/** A wrong, expired or already used code. One type and one message for all three, so nothing tells which. */
public class InvalidCodeException extends RuntimeException {

    public InvalidCodeException() {
        super("El código no es válido.");
    }
}
