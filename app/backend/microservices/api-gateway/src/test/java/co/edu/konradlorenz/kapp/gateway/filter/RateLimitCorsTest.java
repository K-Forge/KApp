package co.edu.konradlorenz.kapp.gateway.filter;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.reactive.server.WebTestClient;

/** The running gateway: the portal, on another origin, can read a refusal and how long to wait. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"kapp.rate-limit.auth-attempts-per-minute=1", "kapp.services.auth=http://127.0.0.1:1"})
class RateLimitCorsTest {

    private static final String PORTAL = "http://localhost:4300";

    @Value("${local.server.port}")
    private int port;

    @Test
    @DisplayName("a 429 carries the CORS headers, with Retry-After exposed")
    void aRefusalIsReadableByThePortal() {
        WebTestClient client = WebTestClient.bindToServer().baseUrl("http://localhost:" + port).build();
        client.post().uri("/auth/login").header("Origin", PORTAL).exchange();
        client.post().uri("/auth/login").header("Origin", PORTAL).exchange()
                .expectStatus().isEqualTo(429)
                .expectHeader().valueEquals("Access-Control-Allow-Origin", PORTAL)
                .expectHeader().valueEquals("Access-Control-Expose-Headers", "Retry-After")
                .expectHeader().exists("Retry-After");
    }
}
