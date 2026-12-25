package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CodeGateTest extends AbstractLostAndFoundTest {

    @Autowired
    CodeGate gate;
    @Autowired
    CodeService codes;

    @BeforeEach
    void clean() {
        mongoTemplate.getCollection("codes").deleteMany(new Document());
        mongoTemplate.getCollection("codeAttempts").deleteMany(new Document());
    }

    private String issue() {
        return codes.issue(CodeKind.HAND_IN, null, DESK).code();
    }

    private String redeem(String code, String account) {
        return gate.redeem(CodeKind.HAND_IN, code, account, spent -> "ok");
    }

    @Test
    void aRightCodeWorksOnceAndThenIsUsed() {
        String code = issue();
        assertThat(redeem(code, ANA)).isEqualTo("ok");
        assertThatThrownBy(() -> redeem(code, ANA)).isInstanceOf(InvalidCodeException.class);
    }

    @Test
    void wrongExpiredAndUsedAnswerTheSameWay() {
        String used = issue();
        redeem(used, ANA);
        String expired = issue();
        mongoTemplate.getCollection("codes").updateOne(new Document("usedAt", null),
                new Document("$set", new Document("expiresAt", new Date(System.currentTimeMillis() - 1000))));

        List<String> messages = new ArrayList<>();
        for (String code : List.of("ZZZZZZZZ", used, expired)) {
            try {
                redeem(code, LUIS);
            } catch (InvalidCodeException e) {
                messages.add(e.getClass().getName() + e.getMessage());
            }
        }
        assertThat(messages).hasSize(3).containsOnly(messages.get(0));
    }

    @Test
    void aCodeIsNotLostWhenTheWorkItAuthorisedFails() {
        String code = issue();
        assertThatThrownBy(() -> gate.redeem(CodeKind.HAND_IN, code, ANA, spent -> {
            throw new IllegalStateException("the insert failed");
        })).isInstanceOf(IllegalStateException.class);

        assertThat(redeem(code, ANA)).isEqualTo("ok");
    }

    @Test
    void aRightCodeWhoseWorkFailsIsNeverCountedAsAGuess() {
        String code = issue();
        for (int i = 0; i < 12; i++) {
            assertThatThrownBy(() -> gate.redeem(CodeKind.HAND_IN, code, ANA, spent -> {
                throw new IllegalStateException("the work failed");
            })).isInstanceOf(IllegalStateException.class);
        }
        // Twelve failures, past the limit of five wrong codes, and the account is not locked.
        assertThat(redeem(code, ANA)).isEqualTo("ok");
    }

    @Test
    void aDeliveryCodeIsNotAHandInCode() {
        String code = codes.issue(CodeKind.DELIVERY, "claim-1", ANA).code();
        assertThatThrownBy(() -> redeem(code, ANA)).isInstanceOf(InvalidCodeException.class);
    }

    @Test
    void twoSimultaneousRequestsWithOneCodeCannotBothSucceed() throws Exception {
        for (int round = 0; round < 10; round++) {
            String code = issue();
            List<Callable<String>> calls = new ArrayList<>();
            for (int i = 0; i < 8; i++) {
                String account = "account-" + round + "-" + i;
                calls.add(() -> redeem(code, account));
            }
            List<Object> results = runTogether(calls);
            assertThat(results.stream().filter("ok"::equals)).as("winners in round " + round).hasSize(1);
            assertThat(results.stream().filter(InvalidCodeException.class::isInstance)).hasSize(7);
        }
    }

    @Test
    void fiveWrongCodesLockTheAccountEvenForARightOne() {
        String right = issue();
        for (int i = 0; i < 5; i++) {
            assertThatThrownBy(() -> redeem("ZZZZZZZZ", ANA)).isInstanceOf(InvalidCodeException.class);
        }
        assertThatThrownBy(() -> redeem(right, ANA)).isInstanceOfSatisfying(TooManyAttemptsException.class,
                e -> assertThat(e.retryAfterSeconds()).isBetween(1L, 15L * 60));

        // Another person is not locked, and the right code was never spent.
        assertThat(redeem(right, LUIS)).isEqualTo("ok");
    }

    @Test
    void aRightCodeDoesNotCountAgainstTheLimit() {
        for (int i = 0; i < 8; i++) {
            assertThat(redeem(issue(), ANA)).isEqualTo("ok");
        }
    }

    @Test
    void aBurstOfGuessesIsStoppedAtTheLimit() throws Exception {
        List<Callable<String>> calls = new ArrayList<>();
        for (int i = 0; i < 40; i++) {
            calls.add(() -> redeem("ZZZZZZZZ", ANA));
        }
        List<Object> results = runTogether(calls);

        assertThat(results.stream().filter(InvalidCodeException.class::isInstance)).hasSize(5);
        assertThat(results.stream().filter(TooManyAttemptsException.class::isInstance)).hasSize(35);
    }

    @Test
    void theWindowRestartsOnceItIsOver() {
        for (int i = 0; i < 6; i++) {
            try {
                redeem("ZZZZZZZZ", ANA);
            } catch (RuntimeException expected) {
                // the sixth is the 429
            }
        }
        mongoTemplate.getCollection("codeAttempts").updateMany(new Document(),
                new Document("$set", new Document("windowEnd", new Date(System.currentTimeMillis() - 1000))));

        assertThat(redeem(issue(), ANA)).isEqualTo("ok");
    }

    /** Runs every call at the same moment and returns each one's result or the exception it threw. */
    private List<Object> runTogether(List<Callable<String>> calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.size());
        try {
            CountDownLatch ready = new CountDownLatch(calls.size());
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Object>> futures = new ArrayList<>();
            for (Callable<String> call : calls) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    try {
                        return call.call();
                    } catch (RuntimeException e) {
                        return e;
                    }
                }));
            }
            ready.await();
            go.countDown();
            List<Object> results = new ArrayList<>();
            for (Future<Object> f : futures) {
                results.add(f.get());
            }
            return results;
        } finally {
            pool.shutdownNow();
        }
    }
}
