package co.edu.konradlorenz.kapp.auth.error;

import java.time.Duration;

/** A session renewed too often. It says nothing about the session, which goes on: the token sent still works. */
public class TooManyRenewalsException extends RuntimeException {

    private final Duration wait;

    public TooManyRenewalsException(Duration wait) {
        super("Too many renewals. Try again in a moment");
        this.wait = wait;
    }

    public Duration getWait() {
        return wait;
    }
}
