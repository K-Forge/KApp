package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.EventType;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.notice.NotificationOutbox;
import co.edu.konradlorenz.kapp.lostandfound.notice.Notices;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionClaimDto;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

/**
 * What Reception decides about a claim: confirm, reject, release. The whole state machine is here and in
 * {@link ClaimTransitions}: each decision moves the claim with an update conditional on the status it expects, and the
 * object the same way, so two decisions at once cannot both win. Each leaves one event, with who did it, in the same
 * transaction. Nobody decides on their own claim, and every refusal is the same 409.
 */
@Service
public class ReceptionDecisionService {

    private static final int MIN_REASON = 5;

    private final MongoTemplate mongo;
    private final ItemEventRepository events;
    private final ClaimTransitions transitions;
    private final CodeService codes;
    private final NotificationOutbox outbox;
    private final TransactionRunner transactions;
    private final Clock clock;

    public ReceptionDecisionService(MongoTemplate mongo, ItemEventRepository events, ClaimTransitions transitions,
                                    CodeService codes, NotificationOutbox outbox, TransactionRunner transactions,
                                    Clock lostAndFoundClock) {
        this.mongo = mongo;
        this.events = events;
        this.transitions = transitions;
        this.codes = codes;
        this.outbox = outbox;
        this.transactions = transactions;
        this.clock = lostAndFoundClock;
    }

    /** The claim becomes CONFIRMED and the object RESERVED. Only one claim can reserve an object. */
    public ReceptionClaimDto confirm(String claimId) {
        String me = CurrentUser.id();
        String eventId = UUID.randomUUID().toString();
        var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        return transactions.run(() -> {
            StoredClaim claim = decidable(claimId, me);
            transitions.move(claimId, List.of(ClaimStatus.PENDING), ClaimStatus.CONFIRMED, now)
                    .orElseThrow(NotFoundOrNotAllowed::conflict);
            if (!transitions.moveItem(claim.itemId(), ItemStatus.IN_STORAGE, ItemStatus.RESERVED)) {
                throw NotFoundOrNotAllowed.conflict();
            }
            events.insert(new StoredItemEvent(eventId, claim.itemId(), EventType.CLAIM_CONFIRMED, now, me, claimId, null));
            outbox.add(eventId, claim.claimantId(), Notices.claimConfirmed(claimId));
            return view(claimId);
        });
    }

    /** The claim becomes REJECTED; the reason stays with Reception and the history, and the owner is not told it. */
    public ReceptionClaimDto reject(String claimId, String rawReason) {
        String reason = reason(rawReason);
        String me = CurrentUser.id();
        String eventId = UUID.randomUUID().toString();
        var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        return transactions.run(() -> {
            StoredClaim claim = decidable(claimId, me);
            transitions.move(claimId, List.of(ClaimStatus.PENDING), ClaimStatus.REJECTED, now, reason)
                    .orElseThrow(NotFoundOrNotAllowed::conflict);
            events.insert(new StoredItemEvent(eventId, claim.itemId(), EventType.CLAIM_REJECTED, now, me, claimId, reason));
            outbox.add(eventId, claim.claimantId(), Notices.claimRejected(claimId));
            return view(claimId);
        });
    }

    /**
     * A confirmed claim ends (the owner never came): the claim becomes CANCELLED, the object goes back to
     * IN_STORAGE and its delivery code stops working. The claims still pending on the object stay in the queue.
     */
    public ReceptionClaimDto release(String claimId, String rawReason) {
        String reason = reason(rawReason);
        String me = CurrentUser.id();
        String eventId = UUID.randomUUID().toString();
        var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        return transactions.run(() -> {
            StoredClaim claim = decidable(claimId, me);
            transitions.move(claimId, List.of(ClaimStatus.CONFIRMED), ClaimStatus.CANCELLED, now)
                    .orElseThrow(NotFoundOrNotAllowed::conflict);
            if (!transitions.moveItem(claim.itemId(), ItemStatus.RESERVED, ItemStatus.IN_STORAGE)) {
                throw new IllegalStateException("A confirmed claim's object was not reserved");
            }
            codes.voidDeliveryCodes(claimId);
            events.insert(new StoredItemEvent(eventId, claim.itemId(), EventType.CLAIM_RELEASED, now, me, claimId, reason));
            outbox.add(eventId, claim.claimantId(), Notices.claimCancelled(claimId));
            return view(claimId);
        });
    }

    /** The claim, 404 when it does not exist, and the one 409 when it is the caller's own. */
    private StoredClaim decidable(String claimId, String me) {
        StoredClaim claim = mongo.findById(claimId, StoredClaim.class);
        if (claim == null) {
            throw NotFoundOrNotAllowed.notFound();
        }
        if (me.equals(claim.claimantId())) {
            throw NotFoundOrNotAllowed.conflict();
        }
        return claim;
    }

    private static String reason(String raw) {
        String reason = raw == null ? "" : raw.strip();
        if (reason.length() < MIN_REASON) {
            throw new BusinessRuleException("Revisa los datos del formulario.",
                    List.of(new ApiError.FieldIssue("reason", "must have at least 5 characters")));
        }
        return reason;
    }

    private ReceptionClaimDto view(String claimId) {
        StoredClaim claim = mongo.findById(claimId, StoredClaim.class);
        StoredItem item = mongo.findById(claim.itemId(), StoredItem.class);
        long pending = mongo.count(new Query(Criteria.where("itemId").is(item.id()).and("status").is(ClaimStatus.PENDING)),
                StoredClaim.class);
        return ItemViews.receptionClaim(claim, item, pending);
    }
}
