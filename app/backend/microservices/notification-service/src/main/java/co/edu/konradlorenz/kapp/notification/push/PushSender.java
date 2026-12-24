package co.edu.konradlorenz.kapp.notification.push;

/**
 * The port to whatever delivers a push to one phone. The service knows only this interface: the
 * provider (Firebase or any other) is an adapter that implements it, and until one exists
 * {@link NoopPushSender} answers instead. An adapter must not log the token.
 */
public interface PushSender {

    /** What happened to one push. */
    enum Outcome {
        /** The provider took it. */
        SENT,
        /** Nothing was sent because no provider is configured. */
        SKIPPED,
        /** The provider says this token will never work again: the device is removed. */
        TOKEN_INVALID,
        /** A temporary failure. The notification stays in the inbox, which is the record. */
        FAILED
    }

    Outcome send(String platform, String token, PushMessage message);
}
