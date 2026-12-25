package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.config.CodeProperties;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredCode;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;

import static org.springframework.data.mongodb.core.query.Criteria.where;

/** Issues and spends one-time codes. The code leaves this class only in {@link IssuedCode}, once. */
@Service
public class CodeService {

    private static final int ISSUE_ATTEMPTS = 5;

    private final MongoTemplate mongo;
    private final CodeHasher hasher;
    private final CodeGenerator generator;
    private final CodeProperties properties;
    private final Clock clock;

    public CodeService(MongoTemplate mongo, CodeHasher hasher, CodeGenerator generator,
                       CodeProperties properties, Clock lostAndFoundClock) {
        this.mongo = mongo;
        this.hasher = hasher;
        this.generator = generator;
        this.properties = properties;
        this.clock = lostAndFoundClock;
    }

    /** The code, in the clear, and when it stops working. */
    public record IssuedCode(String code, Instant expiresAt) {
        @Override
        public String toString() {
            return "IssuedCode[***]";
        }
    }

    public Duration ttl(CodeKind kind) {
        return kind == CodeKind.HAND_IN ? properties.handInTtl() : properties.deliveryTtl();
    }

    public IssuedCode issue(CodeKind kind, String subject, String issuedBy) {
        Instant now = clock.instant();
        Instant expiresAt = now.plus(ttl(kind));
        for (int i = 0; i < ISSUE_ATTEMPTS; i++) {
            String code = generator.next();
            try {
                mongo.insert(new StoredCode(UUID.randomUUID().toString(), kind, hasher.hash(kind, code),
                        subject, issuedBy, now, expiresAt, null, null));
                return new IssuedCode(code, expiresAt);
            } catch (DuplicateKeyException collision) {
                // The same code is live already (31^8 of them: it takes bad luck). Draw another.
            }
        }
        throw new IllegalStateException("Could not draw an unused code");
    }

    /**
     * Spends a code with one conditional update: only a code that exists, has not expired and has not been used
     * matches, and the one request that matches it marks it used. Two requests with the same code cannot both get it.
     * Inside a transaction the spending is undone with it, so a code is not lost to a request that failed after.
     */
    public Optional<StoredCode> spend(CodeKind kind, String code, String spentBy) {
        Instant now = clock.instant();
        Query query = new Query(where("kind").is(kind).and("hash").is(hasher.hash(kind, code))
                .and("usedAt").is(null).and("expiresAt").gt(now));
        return Optional.ofNullable(mongo.findAndModify(query,
                new Update().set("usedAt", now).set("usedBy", spentBy),
                FindAndModifyOptions.options().returnNew(true), StoredCode.class));
    }

    /**
     * Makes every live delivery code of a claim stop working (the claim was withdrawn or released). They are marked
     * used, not removed. Inside a transaction it is undone with it.
     */
    public void voidDeliveryCodes(String claimId) {
        Instant now = clock.instant();
        mongo.updateMulti(new Query(where("kind").is(CodeKind.DELIVERY).and("subject").is(claimId).and("usedAt").is(null)),
                new Update().set("usedAt", now).set("usedBy", "voided"), StoredCode.class);
    }
}
