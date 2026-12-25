package co.edu.konradlorenz.kapp.report;

import io.mongock.runner.springboot.EnableMongock;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.cloud.openfeign.EnableFeignClients;

/**
 * Damage reports: anyone at the university says what is broken and where, and maintenance answers
 * with a state everybody can see. The contract is {@code docs/api/damage-reports.openapi.yaml};
 * every rule of the service is in its descriptions.
 *
 * <p>{@code @EnableMongock} is not optional: Mongock 5.5.1 registers nothing by itself, so without
 * it the indexes the rules rely on are silently never created.
 */
@SpringBootApplication
@EnableMongock
@EnableFeignClients
public class ReportServiceApplication {

    public static void main(String[] args) {
        SpringApplication.run(ReportServiceApplication.class, args);
    }
}
