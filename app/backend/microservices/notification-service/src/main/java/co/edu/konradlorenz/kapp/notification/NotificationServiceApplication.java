package co.edu.konradlorenz.kapp.notification;

import io.mongock.runner.springboot.EnableMongock;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * Each member's inbox, push preferences and devices. Other services leave notifications here
 * through {@code POST /internal/notifications}; nobody else can write to an inbox, and every
 * route a client calls is under {@code /api/notifications/me}.
 *
 * <p>{@code @EnableMongock} is not optional: Mongock 5.5.1 registers nothing by itself, so without
 * it the indexes (the unique idempotency key, the inbox order and the TTL that deletes expired
 * notices) are silently never created.
 */
@SpringBootApplication
@EnableMongock
public class NotificationServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(NotificationServiceApplication.class, args);
    }
}
