package co.edu.konradlorenz.kapp.report.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/** The dispatcher of the notices' outbox runs on a schedule. With the outbox off it finds nothing to do and returns. */
@Configuration
@EnableScheduling
public class NoticeConfig {
}
