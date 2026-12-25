package co.edu.konradlorenz.kapp.lostandfound;

import io.mongock.runner.springboot.EnableMongock;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.cloud.openfeign.EnableFeignClients;

/**
 * Lost and found: objects found on campus, handed in at Reception and claimed by their owners.
 * The contract is {@code docs/api/lost-and-found.openapi.yaml}; every rule of the service is in
 * its descriptions.
 *
 * <p>{@code @EnableMongock} is not optional: Mongock 5.5.1 registers nothing by itself, so without
 * it the indexes (the code TTL, the claim limits) are silently never created.
 */
@SpringBootApplication
@EnableMongock
@EnableFeignClients
public class LostAndFoundServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(LostAndFoundServiceApplication.class, args);
    }
}
