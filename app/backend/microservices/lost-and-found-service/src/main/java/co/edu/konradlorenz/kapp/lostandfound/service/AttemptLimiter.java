package co.edu.konradlorenz.kapp.lostandfound.service;

import com.mongodb.MongoException;
import com.mongodb.client.model.FindOneAndUpdateOptions;
import com.mongodb.client.model.ReturnDocument;
import com.mongodb.client.model.UpdateOptions;
import org.bson.Document;
import org.bson.conversions.Bson;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.List;

/**
 * Counts the attempts at a code per account and window, in one document that a TTL index removes when the window
 * ends. An attempt is counted <em>before</em> the code is looked at, in one atomic update, and given back when the
 * code was right: so a burst of simultaneous guesses cannot all slip past a check made before any of them counted.
 * Nothing here reads or stores a code, or anything but the account's id.
 *
 * <p>It goes through the driver, not through {@link MongoTemplate}'s session, so a count is never rolled back with
 * the transaction of the work that failed.
 */
@Component
public class AttemptLimiter {

    private static final String COLLECTION = "codeAttempts";

    private final MongoTemplate mongo;
    private final Clock clock;

    public AttemptLimiter(MongoTemplate mongo, Clock lostAndFoundClock) {
        this.mongo = mongo;
        this.clock = lostAndFoundClock;
    }

    /**
     * Counts one attempt for {@code key}.
     *
     * @throws TooManyAttemptsException if this attempt is past {@code limit} in the current window
     */
    public void reserve(String key, int limit, Duration window) {
        Instant now = clock.instant();
        Document after = increment(key, now, window);
        if (after.getInteger("count") > limit) {
            long seconds = Math.max(1,
                    Duration.between(now, after.getDate("windowEnd").toInstant()).plusMillis(999).toSeconds());
            throw new TooManyAttemptsException(seconds);
        }
    }

    /** Gives back an attempt that turned out to be a right code. */
    public void refund(String key) {
        mongo.getCollection(COLLECTION).updateOne(
                new Document("_id", key).append("count", new Document("$gt", 0)),
                new Document("$inc", new Document("count", -1)), new UpdateOptions());
    }

    private Document increment(String key, Instant now, Duration window) {
        Date nowDate = Date.from(now);
        Date newEnd = Date.from(now.plus(window));
        Document inWindow = new Document("$gt", List.of("$windowEnd", nowDate));
        // One stage reads the old document: count and windowEnd both restart when the old window is over.
        List<Bson> pipeline = List.of(new Document("$set", new Document()
                .append("count", new Document("$cond", List.of(inWindow, new Document("$add", List.of("$count", 1)), 1)))
                .append("windowEnd", new Document("$cond", List.of(inWindow, "$windowEnd", newEnd)))));
        for (int attempt = 0; ; attempt++) {
            try {
                return mongo.getCollection(COLLECTION).findOneAndUpdate(new Document("_id", key), pipeline,
                        new FindOneAndUpdateOptions().upsert(true).returnDocument(ReturnDocument.AFTER));
            } catch (MongoException e) {
                // Two first attempts upserted the same key at once (E11000, which a command reports as a
                // MongoCommandException); the loser finds the document on its retry.
                if (e.getCode() != 11000 || attempt >= 2) {
                    throw e;
                }
            }
        }
    }
}
