package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.bson.Document;
import org.springframework.data.mongodb.core.MongoTemplate;

/**
 * The limits on claims, as indexes: the database refuses what the rules forbid even when two requests race. Append-only:
 * add a new unit, never edit this.
 */
@ChangeUnit(id = "lost-and-found-claim-indexes-v004", order = "004", author = "kapp")
public class V004_ClaimIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var claims = mongo.getCollection("claims");
        // At most 2 claims by one person on one object: each takes the next attempt number, 1 or 2.
        claims.createIndex(Indexes.compoundIndex(Indexes.ascending("claimantId"), Indexes.ascending("itemId"),
                        Indexes.ascending("attempt")),
                new IndexOptions().unique(true).name("uk_claims_claimant_item_attempt"));
        // At most 3 open claims by one person: each open claim holds a slot, 1 to 3, until it becomes final.
        claims.createIndex(Indexes.compoundIndex(Indexes.ascending("claimantId"), Indexes.ascending("slot")),
                new IndexOptions().unique(true).name("uk_claims_claimant_slot")
                        .partialFilterExpression(new Document("slot", new Document("$exists", true))));
        // The caller's own claims, newest first.
        claims.createIndex(Indexes.compoundIndex(Indexes.ascending("claimantId"),
                        Indexes.descending("createdAt"), Indexes.descending("_id")),
                new IndexOptions().name("ix_claims_claimant"));
        // Reception's queue, by object and status.
        claims.createIndex(Indexes.compoundIndex(Indexes.ascending("itemId"), Indexes.ascending("status")),
                new IndexOptions().name("ix_claims_item_status"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        var claims = mongo.getCollection("claims");
        claims.dropIndex("uk_claims_claimant_item_attempt");
        claims.dropIndex("uk_claims_claimant_slot");
        claims.dropIndex("ix_claims_claimant");
        claims.dropIndex("ix_claims_item_status");
    }
}
