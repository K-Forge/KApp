package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.MyClaimDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

/** The caller's own claims, newest first, by cursor. A claim's description is never in it. */
@Service
public class ClaimListService {

    private static final String FILTERS = "claims";

    private final MongoTemplate mongo;

    public ClaimListService(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    public PageDto<MyClaimDto> mine(String userId, int limit, String rawCursor) {
        Criteria where = Criteria.where("claimantId").is(userId);
        if (rawCursor != null && !rawCursor.isBlank()) {
            PageCursor cursor = PageCursor.decode(rawCursor, FILTERS);
            Date at = Date.from(cursor.instant());
            where = new Criteria().andOperator(where, new Criteria().orOperator(
                    Criteria.where("createdAt").lt(at),
                    Criteria.where("createdAt").is(at).and("_id").lt(cursor.i())));
        }
        List<StoredClaim> found = mongo.find(new Query(where)
                .with(Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("_id"))).limit(limit + 1), StoredClaim.class);
        boolean more = found.size() > limit;
        List<StoredClaim> page = more ? found.subList(0, limit) : found;

        Map<String, StoredItem> items = mongo.find(new Query(Criteria.where("_id")
                .in(page.stream().map(StoredClaim::itemId).distinct().toList())), StoredItem.class).stream()
                .collect(Collectors.toMap(StoredItem::id, Function.identity()));
        String next = null;
        if (more) {
            StoredClaim last = page.get(page.size() - 1);
            next = PageCursor.of(last.createdAt(), last.id(), FILTERS).encode();
        }
        return new PageDto<>(page.stream().map(c -> ItemViews.myClaim(c, items.get(c.itemId()))).toList(), next);
    }
}
