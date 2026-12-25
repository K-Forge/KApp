package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;

class AttemptLimiterTest extends AbstractLostAndFoundTest {

    @Autowired
    AttemptLimiter limiter;

    @BeforeEach
    void clean() {
        mongoTemplate.getCollection("codeAttempts").deleteMany(new Document());
    }

    @Test
    void firstAttemptsOfOneAccountAtTheSameTimeAreAllCounted() throws Exception {
        int threads = 24;
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        try {
            CountDownLatch ready = new CountDownLatch(threads);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<?>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    limiter.reserve("HAND_IN:fresh-account", 1000, Duration.ofMinutes(15));
                    return null;
                }));
            }
            ready.await();
            go.countDown();
            for (Future<?> f : futures) {
                f.get(); // none of them may fail on the duplicate key of the first upsert
            }
        } finally {
            pool.shutdownNow();
        }

        Document counter = mongoTemplate.getCollection("codeAttempts").find(new Document("_id", "HAND_IN:fresh-account")).first();
        assertThat(counter).isNotNull();
        assertThat(counter.getInteger("count")).isEqualTo(threads);
    }
}
