package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** The two lists Reception reads: claims by state in time order, objects by state newest first. Append-only: never edit. */
@ChangeUnit(id = "lost-and-found-reception-indexes-v005", order = "005", author = "kapp")
public class V005_ReceptionIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.getCollection("claims").createIndex(Indexes.compoundIndex(Indexes.ascending("status"),
                Indexes.ascending("createdAt"), Indexes.ascending("_id")), new IndexOptions().name("ix_claims_status_created"));
        mongo.getCollection("items").createIndex(Indexes.compoundIndex(Indexes.ascending("status"),
                Indexes.descending("handedInAt"), Indexes.descending("_id")), new IndexOptions().name("ix_items_status_handedin"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("claims").dropIndex("ix_claims_status_created");
        mongo.getCollection("items").dropIndex("ix_items_status_handedin");
    }
}
