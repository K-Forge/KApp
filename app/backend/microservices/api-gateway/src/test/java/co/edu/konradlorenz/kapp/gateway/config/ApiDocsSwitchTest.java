package co.edu.konradlorenz.kapp.gateway.config;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.reactive.server.WebTestClient;

/** With {@code kapp.api-docs} off, the gateway serves no description of the API. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = "kapp.api-docs=false")
class ApiDocsSwitchTest {

    @Value("${local.server.port}")
    private int port;

    @Test
    @DisplayName("no document, no page and no route to a service's document")
    void nothingDescribesTheApi() {
        WebTestClient client = WebTestClient.bindToServer().baseUrl("http://localhost:" + port).build();
        for (String path : new String[] {"/v3/api-docs", "/v3/api-docs/swagger-config", "/swagger-ui.html",
                "/swagger-ui/index.html", "/users/v3/api-docs", "/semaphore/v3/api-docs",
                "/schedule/v3/api-docs", "/map/v3/api-docs"}) {
            client.get().uri(path).exchange().expectStatus().isNotFound();
        }
    }
}
