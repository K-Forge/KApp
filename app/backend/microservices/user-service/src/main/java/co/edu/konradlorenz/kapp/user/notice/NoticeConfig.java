package co.edu.konradlorenz.kapp.user.notice;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.mongodb.MongoDatabaseFactory;
import org.springframework.data.mongodb.MongoTransactionManager;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Clock;

/**
 * What the outbox needs. The transaction is used only when the outbox is on (see
 * {@link NotificationOutbox#enabled()}), so a server with no notification address never asks MongoDB
 * for one, and starts on a standalone instance as before.
 */
@Configuration
@EnableScheduling
public class NoticeConfig {

    @Bean
    public MongoTransactionManager mongoTransactionManager(MongoDatabaseFactory factory) {
        return new MongoTransactionManager(factory);
    }

    @Bean
    public TransactionTemplate noticeTransaction(MongoTransactionManager manager) {
        return new TransactionTemplate(manager);
    }

    @Bean
    public Clock noticeClock() {
        return Clock.systemUTC();
    }
}
