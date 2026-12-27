package co.edu.konradlorenz.kapp.gateway.filter;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpStatus;
import org.springframework.test.web.reactive.server.WebTestClient;

import static org.assertj.core.api.Assertions.assertThat;

/** The running gateway, with no proxy named: what a caller writes in {@code X-Forwarded-For} counts for nothing. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"kapp.trusted-proxies=", "kapp.rate-limit.auth-attempts-per-minute=2", "kapp.services.auth=http://127.0.0.1:1"})
class ForwardedForThroughTheGatewayTest {

    @Value("${local.server.port}")
    private int port;

    @Test
    @DisplayName("a new address in every request does not start a new count")
    void aForgedAddressDoesNotResetTheLimit() {
        WebTestClient client = WebTestClient.bindToServer().baseUrl("http://localhost:" + port).build();
        for (int attempt = 1; attempt <= 3; attempt++) {
            int status = client.post().uri("/auth/login").header("X-Forwarded-For", "203.0.113." + attempt)
                    .header("Forwarded", "for=198.51.100." + attempt)
                    .exchange().returnResult(Void.class).getStatus().value();
            assertThat(status == HttpStatus.TOO_MANY_REQUESTS.value()).isEqualTo(attempt == 3);
        }
    }
}
