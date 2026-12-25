package co.edu.konradlorenz.kapp.lostandfound.service;

import com.mongodb.MongoException;

/**
 * Two transactions that touch one document do not wait for each other in MongoDB: the second one fails with a
 * write conflict, a transient error. For the code, the claim and the delivery, that is the answer "somebody else
 * got there first", and so is a duplicate key on a unique index that another request filled a moment before (the
 * claim limits rely on it): run again, and the second one then sees what the first left. The callers turn it into the same answer as a state that no longer matches.
 */
public final class WriteConflicts {

    private static final int WRITE_CONFLICT = 112;
    private static final int DUPLICATE_KEY = 11000;

    private WriteConflicts() {
    }

    public static boolean isWriteConflict(Throwable error) {
        for (Throwable t = error; t != null; t = t.getCause() == t ? null : t.getCause()) {
            if (t instanceof MongoException mongo
                    && (mongo.getCode() == WRITE_CONFLICT || mongo.getCode() == DUPLICATE_KEY
                            || mongo.hasErrorLabel(MongoException.TRANSIENT_TRANSACTION_ERROR_LABEL))) {
                return true;
            }
        }
        return false;
    }
}
