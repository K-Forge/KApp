package co.edu.konradlorenz.kapp.report.service;

import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.concurrent.ThreadLocalRandom;
import java.util.function.Supplier;

/**
 * Runs work in one transaction and, when MongoDB aborts it because another transaction touched the same document
 * (a write conflict, which is transient), runs the <em>whole</em> transaction again after a short wait. On the
 * retry the loser sees what the winner wrote and answers as a state that no longer matches, which is the right
 * answer. If the conflict does not clear within {@link #MAX_ATTEMPTS} tries, {@link BusyException} says so: that
 * is a 503, never a made-up 403 or 409.
 *
 * <p><strong>The work can run more than once.</strong> Inside it, write only to MongoDB through the transaction:
 * no log line that names a person, no call to another service, no counter outside the database.
 */
@Component
public class TransactionRunner {

    static final int MAX_ATTEMPTS = 6;

    private final TransactionTemplate transaction;

    public TransactionRunner(TransactionTemplate transaction) {
        this.transaction = transaction;
    }

    public <T> T run(Supplier<T> work) {
        return run(work, MAX_ATTEMPTS);
    }

    public <T> T run(Supplier<T> work, int attempts) {
        RuntimeException last = null;
        for (int attempt = 1; attempt <= attempts; attempt++) {
            try {
                return transaction.execute(status -> work.get());
            } catch (RuntimeException e) {
                if (!WriteConflicts.isWriteConflict(e)) {
                    throw e;
                }
                last = e;
                pause(attempt);
            }
        }
        throw new BusyException(last);
    }

    private static void pause(int attempt) {
        try {
            Thread.sleep(ThreadLocalRandom.current().nextLong(5L * attempt, 20L * attempt + 1));
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
