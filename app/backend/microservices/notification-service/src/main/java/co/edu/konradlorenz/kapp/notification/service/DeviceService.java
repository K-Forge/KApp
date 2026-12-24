package co.edu.konradlorenz.kapp.notification.service;

import co.edu.konradlorenz.kapp.common.error.ConflictException;
import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;
import co.edu.konradlorenz.kapp.notification.web.dto.DeviceRegistrationRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

/**
 * The phones that may receive a person's pushes. A token belongs to one account at a time, and the
 * unique index on it says so: the same phone signing in as somebody else moves its token to them.
 * Nothing here logs a token.
 */
@Service
public class DeviceService {

    /** What was done: the device, and whether it is new for this person. */
    public record Result(StoredDevice device, boolean created) {
    }

    private static final int ATTEMPTS = 3;

    private final MongoTemplate mongo;
    private final Clock clock;
    private final int maxDevices;

    public DeviceService(MongoTemplate mongo, Clock clock,
                         @Value("${kapp.notification.max-devices:10}") int maxDevices) {
        this.mongo = mongo;
        this.clock = clock;
        this.maxDevices = maxDevices;
    }

    public Result register(String userId, DeviceRegistrationRequest request) {
        String platform = request.platform().name();
        for (int attempt = 0; attempt < ATTEMPTS; attempt++) {
            var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
            StoredDevice existing = mongo.findOne(
                    new Query(Criteria.where("token").is(request.token())), StoredDevice.class);
            if (existing != null && existing.userId().equals(userId)) {
                mongo.updateFirst(new Query(Criteria.where("_id").is(existing.id())),
                        new Update().set("lastSeenAt", now).set("platform", platform), StoredDevice.class);
                return new Result(new StoredDevice(existing.id(), userId, platform, existing.token(),
                        existing.registeredAt(), now), false);
            }
            if (existing != null) {
                // The same phone, now somebody else's: it stops delivering the first person's notices.
                mongo.remove(new Query(Criteria.where("_id").is(existing.id())), StoredDevice.class);
            }
            StoredDevice fresh = new StoredDevice(UUID.randomUUID().toString(), userId, platform,
                    request.token(), now, now);
            try {
                mongo.insert(fresh);
            } catch (DuplicateKeyException raced) {
                continue; // another call registered this token first: read it again
            }
            dropBeyondTheCap(userId);
            return new Result(fresh, true);
        }
        throw new ConflictException("The device could not be registered. Try again.");
    }

    /** Idempotent, and it never says whose a device is: another person's is simply not removed. */
    public void remove(String userId, String deviceId) {
        mongo.remove(new Query(Criteria.where("_id").is(deviceId).and("userId").is(userId)),
                StoredDevice.class);
    }

    private void dropBeyondTheCap(String userId) {
        List<StoredDevice> mine = mongo.find(new Query(Criteria.where("userId").is(userId))
                .with(Sort.by(Sort.Order.asc("lastSeenAt"), Sort.Order.asc("registeredAt"))),
                StoredDevice.class);
        for (int i = 0; i < mine.size() - maxDevices; i++) {
            mongo.remove(new Query(Criteria.where("_id").is(mine.get(i).id())), StoredDevice.class);
        }
    }
}
