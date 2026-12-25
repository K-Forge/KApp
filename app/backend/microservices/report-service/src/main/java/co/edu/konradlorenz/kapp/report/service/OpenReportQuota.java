package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ConflictException;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Update;
import org.springframework.stereotype.Component;

import static org.springframework.data.mongodb.core.query.Criteria.where;
import static org.springframework.data.mongodb.core.query.Query.query;

/**
 * Keeps the count of one person's open reports in one document of their own, and the cap of {@value #MAX_OPEN}
 * with it. It is the database that refuses the eleventh, not a count read first: the increment below is conditioned
 * on the count, and two transactions that touch the same document do not both win (MongoDB aborts one, and
 * {@link TransactionRunner} runs it again, now seeing the other's result).
 *
 * <p>It goes through {@link MongoTemplate}, so it is part of the transaction of the report it counts: when that
 * fails, the count is not left raised.
 */
@Component
public class OpenReportQuota {

    static final int MAX_OPEN = 10;
    private static final String COLLECTION = "reportQuota";

    private final MongoTemplate mongo;

    public OpenReportQuota(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    /** @throws ConflictException (409) when the account already has {@value #MAX_OPEN} open reports */
    public void take(String userId) {
        mongo.upsert(query(where("_id").is(userId)), new Update().setOnInsert("open", 0), COLLECTION);
        long taken = mongo.updateFirst(query(where("_id").is(userId).and("open").lt(MAX_OPEN)),
                new Update().inc("open", 1), COLLECTION).getMatchedCount();
        if (taken == 0) {
            throw new ConflictException("Ya tienes 10 reportes abiertos. Espera a que se atiendan algunos.");
        }
    }
}
