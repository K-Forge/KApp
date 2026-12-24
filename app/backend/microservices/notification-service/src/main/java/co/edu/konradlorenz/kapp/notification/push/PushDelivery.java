package co.edu.konradlorenz.kapp.notification.push;

import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import co.edu.konradlorenz.kapp.notification.service.PreferenceService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import jakarta.annotation.PreDestroy;

import java.util.List;

/**
 * Pushes a new notification to the person's phones, if the person's preferences allow it for the
 * topic. {@link #deliver} only hands the work to a {@link PushExecutor} and returns, so the call that
 * left the notification never waits for a provider; when the executor is full the push is dropped
 * and the log carries only the notification id. Best effort and never throws: the notification is
 * already in the inbox, and the push is a nudge to open it. It logs the device id, never the token
 * and never the text.
 */
@Service
public class PushDelivery {

    private static final Logger log = LoggerFactory.getLogger(PushDelivery.class);

    private final MongoTemplate mongo;
    private final PreferenceService preferences;
    private final PushSender sender;
    private final PushExecutor executor;
    private final boolean ownsExecutor;

    /** The provider's adapter when there is a {@link PushSender} bean, and the one that sends nothing if not. */
    public PushDelivery(MongoTemplate mongo, PreferenceService preferences,
                        ObjectProvider<PushSender> senders, ObjectProvider<PushExecutor> executors) {
        this.mongo = mongo;
        this.preferences = preferences;
        this.sender = senders.getIfAvailable(NoopPushSender::new);
        PushExecutor given = executors.getIfAvailable();
        this.ownsExecutor = given == null;
        this.executor = given != null ? given : PushExecutor.bounded(2, 200);
    }

    public void deliver(StoredNotification notification) {
        if (!executor.submit(() -> push(notification))) {
            log.warn("The push of notification {} was dropped: the push queue is full", notification.id());
        }
    }

    @PreDestroy
    void stop() {
        if (ownsExecutor) {
            executor.close();
        }
    }

    private void push(StoredNotification notification) {
        try {
            if (!preferences.pushEnabled(notification.userId(), notification.topic())) {
                return;
            }
            List<StoredDevice> devices = mongo.find(
                    new Query(Criteria.where("userId").is(notification.userId())), StoredDevice.class);
            PushMessage message = new PushMessage(notification.id(), notification.title(),
                    notification.body(), notification.targetKind(), notification.targetId());
            for (StoredDevice device : devices) {
                sendTo(device, message);
            }
        } catch (RuntimeException e) {
            log.warn("The push of notification {} could not be started: {}", notification.id(),
                    e.getClass().getSimpleName());
        }
    }

    private void sendTo(StoredDevice device, PushMessage message) {
        PushSender.Outcome outcome;
        try {
            outcome = sender.send(device.platform(), device.token(), message);
        } catch (RuntimeException e) {
            // The exception text could carry the token: only its type is kept.
            log.warn("The push to device {} failed: {}", device.id(), e.getClass().getSimpleName());
            return;
        }
        if (outcome == PushSender.Outcome.TOKEN_INVALID) {
            mongo.remove(new Query(Criteria.where("_id").is(device.id())), StoredDevice.class);
            log.info("Device {} removed: its token is no longer valid", device.id());
        } else if (outcome == PushSender.Outcome.FAILED) {
            log.warn("The push to device {} failed", device.id());
        }
    }
}
