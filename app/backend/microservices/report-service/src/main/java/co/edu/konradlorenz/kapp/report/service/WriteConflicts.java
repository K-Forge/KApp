package co.edu.konradlorenz.kapp.report.service;

import com.mongodb.MongoException;

/**
 * Two transactions that touch one document do not wait for each other in MongoDB: the second one fails with a
 * write conflict, a transient error. For a report, that is "somebody else got there first": two requests of one
 * person that raise the same counter, or two people joining the same report. So is a duplicate key on the unique
 * index of open reports that another request filled a moment before. Run again, and the second one then sees
 * what the first left, and answers as the state it finds (a 409 for the same damage, for example).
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
