package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.Collection;
import java.util.Optional;

/**
 * The only place a claim changes status, and the only place its {@code slot} is released. Cancelling, rejecting,
 * releasing and delivering all go through {@link #move}, so a step that makes a claim final cannot forget to give the
 * person their place back (a test scans the sources to keep it so). Every change is one conditional update on the
 * status the caller expects, so two requests that act on one claim cannot both succeed.
 */
@Component
public class ClaimTransitions {

    private final MongoTemplate mongo;

    public ClaimTransitions(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    /**
     * Moves a claim to {@code to} if it is in one of {@code from}; empty when it is not (somebody got there first, or
     * the claim is final). A final status takes the claim's {@code slot} away. Returns the claim as it was <em>before</em>,
     * so the caller can tell whether it was {@code CONFIRMED}.
     */
    public Optional<StoredClaim> move(String claimId, Collection<ClaimStatus> from, ClaimStatus to, Instant now) {
        return move(claimId, from, to, now, null);
    }

    /** As {@link #move(String, Collection, ClaimStatus, Instant)}, also keeping the reason Reception gave for a rejection. */
    public Optional<StoredClaim> move(String claimId, Collection<ClaimStatus> from, ClaimStatus to, Instant now,
                                      String rejectionReason) {
        Update update = new Update().set("status", to).set("updatedAt", now);
        if (rejectionReason != null) {
            update.set("rejectionReason", rejectionReason);
        }
        if (!to.isOpen()) {
            update.unset("slot");
        }
        return Optional.ofNullable(mongo.findAndModify(
                new Query(Criteria.where("_id").is(claimId).and("status").in(from)), update,
                FindAndModifyOptions.options().returnNew(false), StoredClaim.class));
    }

    /** An object goes from one status to the next only if it is in the one expected; false when it was not. */
    public boolean moveItem(String itemId, ItemStatus from, ItemStatus to) {
        return mongo.updateFirst(new Query(Criteria.where("_id").is(itemId).and("status").is(from)),
                new Update().set("status", to), co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem.class)
                .getModifiedCount() == 1;
    }

    /**
     * Writes to a claim only if it is still in {@code status}; false when it is not. Asking for a delivery code uses it so
     * that it collides with a release or a cancellation that is happening at the same time (both write the claim): one
     * of the two then runs again and sees what the other did, so a code is never left alive for a claim that ended.
     */
    public boolean touchIfStill(String claimId, ClaimStatus status) {
        return mongo.updateFirst(new Query(Criteria.where("_id").is(claimId).and("status").is(status)),
                new Update().inc("codesIssued", 1), StoredClaim.class).getModifiedCount() == 1;
    }
}
