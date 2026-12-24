package co.edu.konradlorenz.kapp.notification.push;

/** The adapter used while no provider is configured: it sends nothing and says so. */
public class NoopPushSender implements PushSender {

    @Override
    public Outcome send(String platform, String token, PushMessage message) {
        return Outcome.SKIPPED;
    }
}
