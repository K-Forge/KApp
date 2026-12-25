package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionClaimDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionItemDto;
import org.bson.Document;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.aggregation.Aggregation;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.Collection;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * What Reception reads: every object and every claim, with the descriptions and the e-mails. Only reads. The
 * controller that calls it is Reception's alone; nothing else in the service builds these views.
 */
@Service
public class ReceptionListService {

    private final MongoTemplate mongo;

    public ReceptionListService(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    public PageDto<ReceptionItemDto> items(ItemStatus status, String categoryCode, int limit, String rawCursor) {
        String category = categoryCode == null ? "" : categoryCode.strip();
        String filters = "r-items|" + (status == null ? "" : status.name()) + "|" + category;
        Criteria base = new Criteria();
        if (status != null) {
            base = base.and("status").is(status);
        }
        if (!category.isEmpty()) {
            base = base.and("categoryCode").is(category);
        }
        List<StoredItem> found = page(StoredItem.class, base, filters, limit, rawCursor, "handedInAt", true);
        boolean more = found.size() > limit;
        List<StoredItem> page = more ? found.subList(0, limit) : found;
        Map<String, Long> pending = pendingByItem(page.stream().map(StoredItem::id).toList());
        String next = more ? PageCursor.of(page.get(page.size() - 1).handedInAt(), page.get(page.size() - 1).id(), filters).encode() : null;
        return new PageDto<>(page.stream().map(i -> ItemViews.reception(i, pending.getOrDefault(i.id(), 0L))).toList(), next);
    }

    /** {@code PENDING} (the default) is the queue, oldest first; any other state is newest first. */
    public PageDto<ReceptionClaimDto> claims(ClaimStatus status, int limit, String rawCursor) {
        ClaimStatus wanted = status == null ? ClaimStatus.PENDING : status;
        String filters = "r-claims|" + wanted.name();
        boolean newestFirst = wanted != ClaimStatus.PENDING;
        List<StoredClaim> found = page(StoredClaim.class, Criteria.where("status").is(wanted), filters, limit, rawCursor,
                "createdAt", newestFirst);
        boolean more = found.size() > limit;
        List<StoredClaim> page = more ? found.subList(0, limit) : found;
        List<String> itemIds = page.stream().map(StoredClaim::itemId).distinct().toList();
        Map<String, StoredItem> items = mongo.find(new Query(Criteria.where("_id").in(itemIds)), StoredItem.class)
                .stream().collect(Collectors.toMap(StoredItem::id, Function.identity()));
        Map<String, Long> pending = pendingByItem(itemIds);
        String next = more ? PageCursor.of(page.get(page.size() - 1).createdAt(), page.get(page.size() - 1).id(), filters).encode() : null;
        return new PageDto<>(page.stream().map(c -> ItemViews.receptionClaim(c, items.get(c.itemId()),
                pending.getOrDefault(c.itemId(), 0L))).toList(), next);
    }

    private <T> List<T> page(Class<T> type, Criteria base, String filters, int limit, String rawCursor, String field,
                             boolean newestFirst) {
        Criteria where = base;
        if (rawCursor != null && !rawCursor.isBlank()) {
            PageCursor cursor = PageCursor.decode(rawCursor, filters);
            Date at = Date.from(cursor.instant());
            where = new Criteria().andOperator(base, new Criteria().orOperator(
                    newestFirst ? Criteria.where(field).lt(at) : Criteria.where(field).gt(at),
                    (newestFirst ? Criteria.where(field).is(at).and("_id").lt(cursor.i())
                            : Criteria.where(field).is(at).and("_id").gt(cursor.i()))));
        }
        Sort.Direction direction = newestFirst ? Sort.Direction.DESC : Sort.Direction.ASC;
        return mongo.find(new Query(where).with(Sort.by(new Sort.Order(direction, field), new Sort.Order(direction, "_id")))
                .limit(limit + 1), type);
    }

    private Map<String, Long> pendingByItem(Collection<String> itemIds) {
        Map<String, Long> out = new HashMap<>();
        if (itemIds.isEmpty()) {
            return out;
        }
        mongo.aggregate(Aggregation.newAggregation(
                Aggregation.match(Criteria.where("status").is(ClaimStatus.PENDING).and("itemId").in(itemIds)),
                Aggregation.group("itemId").count().as("n")), "claims", Document.class)
                .forEach(d -> out.put(d.getString("_id"), ((Number) d.get("n")).longValue()));
        return out;
    }
}
