package co.edu.konradlorenz.kapp.lostandfound.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/** The dispatcher of the outbox runs on a schedule. With the outbox off it finds nothing to do and returns. */
@Configuration
@EnableScheduling
public class NoticeConfig {
}
