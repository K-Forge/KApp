package co.edu.konradlorenz.kapp.gateway.filter;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpStatus;
import org.springframework.test.web.reactive.server.WebTestClient;

import static org.assertj.core.api.Assertions.assertThat;

/** The running gateway as it starts: a proxy on the same machine is believed for the address it appended. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"kapp.rate-limit.auth-attempts-per-minute=2", "kapp.services.auth=http://127.0.0.1:1"})
class ForwardedForFromLoopbackTest {

    @Value("${local.server.port}")
    private int port;

    @Test
    @DisplayName("the address the proxy appended is counted, and not the one the caller wrote before it")
    void theAppendedAddressIsCounted() {
        WebTestClient client = WebTestClient.bindToServer().baseUrl("http://127.0.0.1:" + port).build();
        for (int attempt = 1; attempt <= 3; attempt++) {
            assertThat(limited(client, "198.51.100." + attempt + ", 203.0.113.7")).isEqualTo(attempt == 3);
        }
        // Somebody else behind the same proxy still gets in.
        assertThat(limited(client, "198.51.100.9, 203.0.113.8")).isFalse();
    }

    private static boolean limited(WebTestClient client, String forwardedFor) {
        return client.post().uri("/auth/login").header("X-Forwarded-For", forwardedFor)
                .exchange().returnResult(Void.class).getStatus().value() == HttpStatus.TOO_MANY_REQUESTS.value();
    }
}
