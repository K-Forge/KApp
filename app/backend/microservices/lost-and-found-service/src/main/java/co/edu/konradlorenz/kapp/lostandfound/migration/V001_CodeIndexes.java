package co.edu.konradlorenz.kapp.lostandfound.migration;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;

/** Indexes of the one-time codes and of the wrong-attempt counters. Append-only: add a new unit, never edit this. */
@ChangeUnit(id = "lost-and-found-code-indexes-v001", order = "001", author = "kapp")
public class V001_CodeIndexes {

    @Execution
    public void execute(MongoTemplate mongo) {
        var codes = mongo.getCollection("codes");
        // Spending finds a code by its kind and hash; two codes never share one.
        codes.createIndex(Indexes.compoundIndex(Indexes.ascending("kind"), Indexes.ascending("hash")),
                new IndexOptions().unique(true).name("uk_codes_kind_hash"));
        // The database removes a code once it expires.
        codes.createIndex(Indexes.ascending("expiresAt"),
                new IndexOptions().expireAfter(0L, java.util.concurrent.TimeUnit.SECONDS).name("ttl_codes_expires_at"));

        // A counter lives as long as its window.
        mongo.getCollection("codeAttempts").createIndex(Indexes.ascending("windowEnd"),
                new IndexOptions().expireAfter(0L, java.util.concurrent.TimeUnit.SECONDS).name("ttl_code_attempts_window"));
    }

    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        mongo.getCollection("codes").dropIndex("uk_codes_kind_hash");
        mongo.getCollection("codes").dropIndex("ttl_codes_expires_at");
        mongo.getCollection("codeAttempts").dropIndex("ttl_code_attempts_window");
    }
}
