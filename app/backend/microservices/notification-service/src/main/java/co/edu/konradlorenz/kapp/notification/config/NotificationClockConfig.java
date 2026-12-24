package co.edu.konradlorenz.kapp.notification.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Clock;

/** UTC: a notification's {@code createdAt} orders the inbox and is the same on every machine. */
@Configuration
public class NotificationClockConfig {

    @Bean
    public Clock notificationClock() {
        return Clock.systemUTC();
    }
}
