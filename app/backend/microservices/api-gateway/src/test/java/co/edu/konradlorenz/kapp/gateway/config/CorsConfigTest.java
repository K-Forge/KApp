package co.edu.konradlorenz.kapp.gateway.config;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.mock.http.server.reactive.MockServerHttpRequest;
import org.springframework.mock.web.server.MockServerWebExchange;
import org.springframework.web.cors.reactive.CorsWebFilter;
import reactor.core.publisher.Mono;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class CorsConfigTest {

    private static final String PORTAL = "http://localhost:4300";

    private final CorsWebFilter filter = new CorsConfig().corsWebFilter(List.of(PORTAL));

    private MockServerWebExchange ask(String origin) {
        MockServerWebExchange exchange = MockServerWebExchange.from(
                MockServerHttpRequest.get("http://localhost:8080/api/lost-and-found/reception/deliveries")
                        .header(HttpHeaders.ORIGIN, origin).build());
        filter.filter(exchange, e -> Mono.empty()).block();
        return exchange;
    }

    @Test
    @DisplayName("the portal's origin may read Retry-After, so a locked desk can say how long is left")
    void allowedOriginReadsRetryAfter() {
        HttpHeaders headers = ask(PORTAL).getResponse().getHeaders();

        assertThat(headers.getAccessControlAllowOrigin()).isEqualTo(PORTAL);
        assertThat(headers.getAccessControlExposeHeaders()).containsExactly("Retry-After");
    }

    @Test
    @DisplayName("an origin that is not allowed gets neither the permission nor the exposed header")
    void otherOriginGetsNothing() {
        MockServerWebExchange exchange = ask("http://evil.example");

        assertThat(exchange.getResponse().getStatusCode()).isNotNull();
        assertThat(exchange.getResponse().getHeaders().getAccessControlExposeHeaders()).isEmpty();
        assertThat(exchange.getResponse().getHeaders().getAccessControlAllowOrigin()).isNull();
    }
}
