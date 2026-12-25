package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.domain.EventType;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.notice.NotificationOutbox;
import co.edu.konradlorenz.kapp.lostandfound.notice.Notices;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.DeliveryDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInCodeDto;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

/**
 * The end of a claim: the owner asks for a code, Reception types it and the object leaves. Both halves are one
 * transaction each. The code only leaves this class in the answer to its owner.
 */
@Service
public class DeliveryService {

    private final MongoTemplate mongo;
    private final ItemEventRepository events;
    private final ClaimTransitions transitions;
    private final CodeService codes;
    private final CodeGate gate;
    private final NotificationOutbox outbox;
    private final TransactionRunner transactions;
    private final Clock clock;

    public DeliveryService(MongoTemplate mongo, ItemEventRepository events, ClaimTransitions transitions,
                           CodeService codes, CodeGate gate, NotificationOutbox outbox, TransactionRunner transactions, Clock lostAndFoundClock) {
        this.mongo = mongo;
        this.events = events;
        this.transitions = transitions;
        this.codes = codes;
        this.gate = gate;
        this.outbox = outbox;
        this.transactions = transactions;
        this.clock = lostAndFoundClock;
    }

    /**
     * A code for the owner of a confirmed claim; any older code of the claim stops working. Somebody else's claim is
     * 404 as if it did not exist, and a claim in any other state 409, so the app shows no code.
     */
    public CodeService.IssuedCode issueCode(String claimId) {
        String me = CurrentUser.id();
        String eventId = UUID.randomUUID().toString();
        var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        return transactions.run(() -> {
            StoredClaim claim = mongo.findById(claimId, StoredClaim.class);
            if (claim == null || !me.equals(claim.claimantId())) {
                throw NotFoundOrNotAllowed.notFound();
            }
            if (!transitions.touchIfStill(claimId, ClaimStatus.CONFIRMED)) {
                throw NotFoundOrNotAllowed.conflict();
            }
            codes.voidDeliveryCodes(claimId);
            CodeService.IssuedCode issued = codes.issue(CodeKind.DELIVERY, claimId, me);
            events.insert(new StoredItemEvent(eventId, claim.itemId(), EventType.DELIVERY_CODE_ISSUED, now, me, claimId, null));
            return issued;
        });
    }

    /**
     * Closes a delivery with the code the owner shows. The code is spent, the claim is COMPLETED, the object
     * DELIVERED and every other pending claim on it CANCELLED (each through {@link ClaimTransitions}, so it gives its
     * place back), with one event for each, or none of it happens and the code is not spent.
     */
    public DeliveryDto deliver(String code) {
        String me = CurrentUser.id();
        return gate.redeem(CodeKind.DELIVERY, code, me, spent -> {
            var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
            StoredClaim claim = mongo.findById(spent.subject(), StoredClaim.class);
            if (claim == null || me.equals(claim.claimantId())) {
                throw NotFoundOrNotAllowed.conflict();
            }
            transitions.move(claim.id(), List.of(ClaimStatus.CONFIRMED), ClaimStatus.COMPLETED, now)
                    .orElseThrow(NotFoundOrNotAllowed::conflict);
            if (!transitions.moveItem(claim.itemId(), ItemStatus.RESERVED, ItemStatus.DELIVERED)) {
                throw new IllegalStateException("A confirmed claim's object was not reserved");
            }
            StoredItem item = mongo.findById(claim.itemId(), StoredItem.class);
            String deliveredId = UUID.randomUUID().toString();
            events.insert(new StoredItemEvent(deliveredId, claim.itemId(), EventType.DELIVERED, now, me, claim.id(), null));
            outbox.add(deliveredId, item.handedInBy(), Notices.handedInDelivered(item.id()));
            List<StoredClaim> others = mongo.find(new Query(Criteria.where("itemId").is(claim.itemId())
                    .and("status").is(ClaimStatus.PENDING)), StoredClaim.class);
            for (StoredClaim other : others) {
                transitions.move(other.id(), List.of(ClaimStatus.PENDING), ClaimStatus.CANCELLED, now)
                        .orElseThrow(NotFoundOrNotAllowed::conflict);
                String cancelledId = UUID.randomUUID().toString();
                events.insert(new StoredItemEvent(cancelledId, claim.itemId(), EventType.CLAIM_CANCELLED, now, me,
                        other.id(), null));
                outbox.add(cancelledId, other.claimantId(), Notices.claimCancelled(other.id()));
            }
            return new DeliveryDto("Entrega confirmada", claim.id(), claim.claimantEmail(),
                    ItemViews.reception(mongo.findById(claim.itemId(), StoredItem.class), 0), now);
        });
    }

    /** For the controller: the body a member gets. */
    public static HandInCodeDto asBody(CodeService.IssuedCode issued) {
        return new HandInCodeDto(issued.code(), issued.expiresAt());
    }
}
