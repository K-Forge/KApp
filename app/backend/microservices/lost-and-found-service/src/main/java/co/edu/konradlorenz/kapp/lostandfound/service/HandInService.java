package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.domain.Category;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.domain.EventType;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.place.MapPort;
import co.edu.konradlorenz.kapp.lostandfound.place.ResolvedPlace;
import co.edu.konradlorenz.kapp.lostandfound.place.UnknownPlaceException;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemRepository;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

/** Takes an object in: validates the whole form, then spends the code and writes the object and its event together. */
@Service
public class HandInService {

    static final ZoneId CAMPUS = ZoneId.of("America/Bogota");
    static final Duration OLDEST = Duration.ofDays(30);
    /** A phone clock that runs a little fast: up to this far ahead is accepted and kept as the server's time. */
    static final Duration CLOCK_SKEW = Duration.ofMinutes(5);

    private final CodeGate gate;
    private final ItemRepository items;
    private final ItemEventRepository events;
    private final MapPort map;
    private final Clock clock;

    public HandInService(CodeGate gate, ItemRepository items, ItemEventRepository events, MapPort map,
                         Clock lostAndFoundClock) {
        this.gate = gate;
        this.items = items;
        this.events = events;
        this.map = map;
        this.clock = lostAndFoundClock;
    }

    public HandedInItemDto handIn(HandInRequest form) {
        Instant now = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        Category category = validate(form, now);
        // The map is asked before the code is touched: a place it does not know is a 400 and one it cannot
        // answer is a 503, and neither spends the code nor counts as an attempt.
        ResolvedPlace place = resolvePlace(form);

        // The ids are drawn once, here: the work below can run again if a conflict aborts its transaction, and
        // a second run must write the same object, not another.
        String userId = CurrentUser.id();
        String email = CurrentUser.email();
        String itemId = UUID.randomUUID().toString();
        String eventId = UUID.randomUUID().toString();
        Instant foundAt = form.foundAt().toInstant().truncatedTo(ChronoUnit.MILLIS);
        if (foundAt.isAfter(now)) {
            foundAt = now; // validate() has refused anything beyond the skew
        }
        Instant found = foundAt;

        StoredItem item = gate.redeem(CodeKind.HAND_IN, form.handInCode(), userId, spent -> {
            StoredItem stored = items.insert(new StoredItem(itemId, category.name(), form.description().strip(),
                    place.buildingCode(), place.buildingName(), place.floorCode(), place.floorName(),
                    place.spaceCode(), place.spaceName(), found, found.atZone(CAMPUS).toLocalDate().toString(),
                    ItemStatus.IN_STORAGE, userId, email, now));
            events.insert(new StoredItemEvent(eventId, itemId, EventType.HANDED_IN, now, userId, null, null));
            return stored;
        });
        return ItemViews.handedIn(item);
    }

    /** Everything that can be wrong with the form, before a code is touched: a 400 spends nothing and counts nothing. */
    private Category validate(HandInRequest form, Instant now) {
        List<ApiError.FieldIssue> issues = new ArrayList<>();
        Category category = Category.byCode(form.categoryCode()).orElse(null);
        if (category == null) {
            issues.add(new ApiError.FieldIssue("categoryCode", "is not one of the categories"));
        }
        if (form.description().isBlank() || form.description().strip().length() < 5) {
            issues.add(new ApiError.FieldIssue("description", "must have at least 5 characters"));
        }
        Instant foundAt = form.foundAt().toInstant();
        if (foundAt.isAfter(now.plus(CLOCK_SKEW))) {
            issues.add(new ApiError.FieldIssue("foundAt", "cannot be more than 5 minutes in the future"));
        } else if (foundAt.isBefore(now.minus(OLDEST))) {
            issues.add(new ApiError.FieldIssue("foundAt", "cannot be older than 30 days"));
        }
        if (blankToNull(form.place().floorCode()) == null && blankToNull(form.place().spaceCode()) != null) {
            issues.add(new ApiError.FieldIssue("place.spaceCode", "needs a floorCode"));
        }
        if (!issues.isEmpty()) {
            throw new BusinessRuleException("Revisa los datos del formulario.", issues);
        }
        return category;
    }

    private ResolvedPlace resolvePlace(HandInRequest form) {
        try {
            return map.resolve(form.place().buildingCode().strip(), blankToNull(form.place().floorCode()),
                    blankToNull(form.place().spaceCode()));
        } catch (UnknownPlaceException unknown) {
            throw new BusinessRuleException("Revisa el lugar del formulario.",
                    List.of(new ApiError.FieldIssue(unknown.field(), unknown.getMessage())));
        }
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.strip();
    }
}
