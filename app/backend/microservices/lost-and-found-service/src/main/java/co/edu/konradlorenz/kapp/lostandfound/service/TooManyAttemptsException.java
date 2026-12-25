package co.edu.konradlorenz.kapp.lostandfound.service;

/** Too many wrong codes from one account; nothing is accepted from it, a right code included, until the window ends. */
public class TooManyAttemptsException extends RuntimeException {

    private final long retryAfterSeconds;

    public TooManyAttemptsException(long retryAfterSeconds) {
        super("Demasiados intentos. Vuelve a intentarlo en unos minutos.");
        this.retryAfterSeconds = retryAfterSeconds;
    }

    public long retryAfterSeconds() {
        return retryAfterSeconds;
    }
}
