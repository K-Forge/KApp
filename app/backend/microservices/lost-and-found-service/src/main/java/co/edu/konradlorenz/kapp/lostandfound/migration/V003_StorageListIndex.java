package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** The public list: what is in storage, newest first, with _id to break a tie. Append-only: add a unit, never edit this. */
@ChangeUnit(id = "lost-and-found-storage-list-index-v003", order = "003", author = "kapp")
public class V003_StorageListIndex {

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.getCollection("items").createIndex(Indexes.compoundIndex(Indexes.ascending("status"),
                        Indexes.descending("handedInAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_items_storage"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("items").dropIndex("ix_items_storage");
    }
}
