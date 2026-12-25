package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.EventType;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.repository.ClaimRepository;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ClaimRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.MyClaimDto;
import org.springframework.data.mongodb.core.FindAndModifyOptions;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;

/**
 * Claims. A claim, its history event and what it touches are one transaction.
 *
 * <p><strong>The limits survive two requests at once.</strong> Counting and then inserting would let two inserts, which
 * do not collide with each other, both pass. So each claim takes a numbered place the database keeps unique: its
 * {@code attempt} on that object for that person (at most 2) and its {@code slot} among that person's open claims (at
 * most 3). Two requests that pick the same place collide on the index, the transaction runs again and the second
 * one counts what the first left.
 */
@Service
public class ClaimService {

    static final int MAX_PER_ITEM = 2;
    static final int MAX_OPEN = 3;

    private final MongoTemplate mongo;
    private final ClaimRepository claims;
    private final ItemEventRepository events;
    private final TransactionRunner transactions;
    private final Clock clock;

    public ClaimService(MongoTemplate mongo, ClaimRepository claims, ItemEventRepository events,
                        TransactionRunner transactions, Clock lostAndFoundClock) {
        this.mongo = mongo;
        this.claims = claims;
        this.events = events;
        this.transactions = transactions;
        this.clock = lostAndFoundClock;
    }

    public MyClaimDto submit(String itemId, ClaimRequest request) {
        String me = CurrentUser.id();
        String email = CurrentUser.email();
        String claimId = UUID.randomUUID().toString();
        String eventId = UUID.randomUUID().toString();
        var now = clock.instant().truncatedTo(ChronoUnit.MILLIS);

        // The work can run again if a conflict aborts the transaction: the ids are drawn once, above.
        return transactions.run(() -> {
            StoredItem item = mongo.findById(itemId, StoredItem.class);
            if (item == null) {
                throw NotFoundOrNotAllowed.notFound();
            }
            // The same 409 for the finder as for a limit or a late claim: the answer never says who handed it in.
            if (item.status() != ItemStatus.IN_STORAGE || me.equals(item.handedInBy())) {
                throw NotFoundOrNotAllowed.conflict();
            }
            // Touch the object so that a claim and the confirmation of another one cannot both pass unseen.
            StoredItem touched = mongo.findAndModify(
                    new Query(Criteria.where("_id").is(itemId).and("status").is(ItemStatus.IN_STORAGE)),
                    new Update().inc("claimsSent", 1), FindAndModifyOptions.options().returnNew(true), StoredItem.class);
            if (touched == null) {
                throw NotFoundOrNotAllowed.conflict();
            }

            List<StoredClaim> mine = mongo.find(new Query(new Criteria().andOperator(
                    Criteria.where("claimantId").is(me),
                    new Criteria().orOperator(Criteria.where("itemId").is(itemId),
                            Criteria.where("slot").exists(true)))), StoredClaim.class);
            int sentOnThisItem = (int) mine.stream().filter(c -> c.itemId().equals(itemId)).count();
            Set<Integer> slots = new HashSet<>();
            mine.stream().filter(c -> c.slot() != null).forEach(c -> slots.add(c.slot()));
            if (sentOnThisItem >= MAX_PER_ITEM) {
                throw NotFoundOrNotAllowed.conflict();
            }
            Integer slot = null;
            for (int candidate = 1; candidate <= MAX_OPEN && slot == null; candidate++) {
                if (!slots.contains(candidate)) {
                    slot = candidate;
                }
            }
            if (slot == null) {
                throw NotFoundOrNotAllowed.conflict();
            }

            StoredClaim claim = claims.insert(new StoredClaim(claimId, itemId, me, email, request.description().strip(),
                    ClaimStatus.PENDING, sentOnThisItem + 1, slot, now, now));
            events.insert(new StoredItemEvent(eventId, itemId, EventType.CLAIM_SUBMITTED, now, me, claimId, null));
            return ItemViews.myClaim(claim, item);
        });
    }
}
