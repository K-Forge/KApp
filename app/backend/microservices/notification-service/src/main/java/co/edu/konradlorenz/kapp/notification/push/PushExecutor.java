package co.edu.konradlorenz.kapp.notification.push;

import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Where a push runs, away from the request that left the notification. Few threads and a queue with
 * a limit: when both are full {@link #submit} says no and the push is dropped, because a slow
 * provider must never hold up the producers (they time out and send one message after another). The
 * inbox is the record; the push is only a nudge.
 */
public final class PushExecutor implements AutoCloseable {

    private final ExecutorService pool; // null: run in the caller, for tests that must not depend on time

    private PushExecutor(ExecutorService pool) {
        this.pool = pool;
    }

    public static PushExecutor bounded(int threads, int queue) {
        AtomicInteger count = new AtomicInteger();
        ThreadFactory factory = task -> {
            Thread thread = new Thread(task, "push-" + count.incrementAndGet());
            thread.setDaemon(true);
            return thread;
        };
        return new PushExecutor(new ThreadPoolExecutor(threads, threads, 0L, TimeUnit.MILLISECONDS,
                new ArrayBlockingQueue<>(queue), factory, new ThreadPoolExecutor.AbortPolicy()));
    }

    /** Runs each push in the thread that asks. Only for tests. */
    public static PushExecutor synchronous() {
        return new PushExecutor(null);
    }

    /** @return false when the queue is full and the push was not accepted */
    public boolean submit(Runnable push) {
        if (pool == null) {
            push.run();
            return true;
        }
        try {
            pool.execute(push);
            return true;
        } catch (RejectedExecutionException full) {
            return false;
        }
    }

    @Override
    public void close() {
        if (pool != null) {
            pool.shutdownNow();
        }
    }
}
