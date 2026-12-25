package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ItemHistoryDto;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Service;

/** Reads an object's history: only reads, since nothing in this service changes or removes an event. */
@Service
public class ItemHistoryService {

    private final MongoTemplate mongo;

    public ItemHistoryService(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    public ItemHistoryDto of(String itemId) {
        if (!mongo.exists(new Query(Criteria.where("_id").is(itemId)), StoredItem.class)) {
            throw NotFoundOrNotAllowed.notFound();
        }
        var events = mongo.find(new Query(Criteria.where("itemId").is(itemId))
                .with(Sort.by(Sort.Order.asc("at"), Sort.Order.asc("_id"))), StoredItemEvent.class).stream()
                .map(e -> new ItemHistoryDto.Event(e.id(), e.type().name(), e.at(), e.actorId(), e.claimId(), e.reason()))
                .toList();
        return new ItemHistoryDto(itemId, events);
    }
}
