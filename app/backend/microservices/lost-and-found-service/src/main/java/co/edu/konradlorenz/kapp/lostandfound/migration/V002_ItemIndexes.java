package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** Indexes of what a person handed in and of the history. Append-only: add a new unit, never edit this. */
@ChangeUnit(id = "lost-and-found-item-indexes-v002", order = "002", author = "kapp")
public class V002_ItemIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var items = mongo.getCollection("items");
        // What one person handed in.
        items.createIndex(Indexes.compoundIndex(Indexes.ascending("handedInBy"),
                        Indexes.descending("handedInAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_items_handed_in_by"));
        // An object's history, oldest first.
        mongo.getCollection("itemEvents").createIndex(Indexes.compoundIndex(Indexes.ascending("itemId"),
                        Indexes.ascending("at"), Indexes.ascending("_id")),
                new IndexOptions().name("ix_item_events_item"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("items").dropIndex("ix_items_handed_in_by");
        mongo.getCollection("itemEvents").dropIndex("ix_item_events_item");
    }
}
