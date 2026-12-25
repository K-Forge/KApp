package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PublicItemDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

import java.util.Date;
import java.util.List;
import java.util.function.Function;

/** The lists a member reads, newest first by cursor. Only reads: nothing here changes or removes an object. */
@Service
public class ItemListService {

    private final MongoTemplate mongo;

    public ItemListService(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    /** What is in storage: category, place and day, and nothing else. */
    public PageDto<PublicItemDto> inStorage(String categoryCode, String buildingCode, int limit, String cursor) {
        String filters = "storage|" + nullToEmpty(categoryCode) + "|" + nullToEmpty(buildingCode);
        Criteria where = Criteria.where("status").is(ItemStatus.IN_STORAGE);
        if (categoryCode != null && !categoryCode.isBlank()) {
            where = where.and("categoryCode").is(categoryCode.strip());
        }
        if (buildingCode != null && !buildingCode.isBlank()) {
            where = where.and("buildingCode").is(buildingCode.strip());
        }
        return page(where, filters, limit, cursor, ItemViews::publicItem);
    }

    /** What the caller handed in, with where each stands. Only the caller's own. */
    public PageDto<HandedInItemDto> handedInBy(String userId, int limit, String cursor) {
        return page(Criteria.where("handedInBy").is(userId), "mine", limit, cursor, ItemViews::handedIn);
    }

    private <T> PageDto<T> page(Criteria base, String filters, int limit, String rawCursor,
                                Function<StoredItem, T> view) {
        Criteria where = base;
        if (rawCursor != null && !rawCursor.isBlank()) {
            PageCursor cursor = PageCursor.decode(rawCursor, filters);
            Date at = Date.from(cursor.instant());
            where = new Criteria().andOperator(base, new Criteria().orOperator(
                    Criteria.where("handedInAt").lt(at),
                    Criteria.where("handedInAt").is(at).and("_id").lt(cursor.i())));
        }
        Query query = new Query(where).with(Sort.by(Sort.Order.desc("handedInAt"), Sort.Order.desc("_id")))
                .limit(limit + 1);
        List<StoredItem> found = mongo.find(query, StoredItem.class);
        boolean more = found.size() > limit;
        List<StoredItem> pageItems = more ? found.subList(0, limit) : found;
        String next = null;
        if (more) {
            StoredItem last = pageItems.get(pageItems.size() - 1);
            next = PageCursor.of(last.handedInAt(), last.id(), filters).encode();
        }
        return new PageDto<>(pageItems.stream().map(view).toList(), next);
    }

    private static String nullToEmpty(String value) {
        return value == null ? "" : value.strip();
    }
}
