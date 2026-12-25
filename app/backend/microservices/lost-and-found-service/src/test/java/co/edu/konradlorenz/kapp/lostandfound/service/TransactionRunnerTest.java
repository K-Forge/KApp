package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import com.mongodb.MongoException;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TransactionRunnerTest extends AbstractLostAndFoundTest {

    @Autowired
    TransactionRunner runner;

    private static MongoException writeConflict() {
        MongoException e = new MongoException(112, "WriteConflict");
        e.addLabel(MongoException.TRANSIENT_TRANSACTION_ERROR_LABEL);
        return e;
    }

    @Test
    void aTransientConflictRunsTheWholeTransactionAgain() {
        AtomicInteger runs = new AtomicInteger();
        String result = runner.run(() -> {
            if (runs.incrementAndGet() < 3) {
                throw writeConflict();
            }
            return "done";
        });
        assertThat(result).isEqualTo("done");
        assertThat(runs).hasValue(3);
    }

    @Test
    void aDuplicateKeyFromARequestThatRacedRunsAgainToo() {
        AtomicInteger runs = new AtomicInteger();
        String result = runner.run(() -> {
            if (runs.incrementAndGet() < 2) {
                throw new org.springframework.dao.DuplicateKeyException("dup",
                        new com.mongodb.MongoException(11000, "E11000 duplicate key"));
            }
            return "done";
        });
        assertThat(result).isEqualTo("done");
        assertThat(runs).hasValue(2);
    }

    @Test
    void aConflictThatNeverClearsIsBusyNotAWrongCode() {
        AtomicInteger runs = new AtomicInteger();
        assertThatThrownBy(() -> runner.run(() -> {
            runs.incrementAndGet();
            throw writeConflict();
        })).isInstanceOf(BusyException.class);
        assertThat(runs).hasValue(TransactionRunner.MAX_ATTEMPTS);
    }

    @Test
    void anyOtherFailureIsNotRetried() {
        AtomicInteger runs = new AtomicInteger();
        assertThatThrownBy(() -> runner.run(() -> {
            runs.incrementAndGet();
            throw new IllegalStateException("a real failure");
        })).isInstanceOf(IllegalStateException.class);
        assertThat(runs).hasValue(1);
    }
}
