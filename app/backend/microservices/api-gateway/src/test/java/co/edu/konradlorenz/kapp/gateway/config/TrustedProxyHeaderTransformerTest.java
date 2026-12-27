package co.edu.konradlorenz.kapp.gateway.config;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.server.reactive.ServerHttpRequest;
import org.springframework.mock.http.server.reactive.MockServerHttpRequest;

import java.net.InetSocketAddress;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TrustedProxyHeaderTransformerTest {

    private static ServerHttpRequest from(List<String> proxies, String peer, String... headers) {
        var request = MockServerHttpRequest.get("http://gateway:8080/auth/health")
                .remoteAddress(new InetSocketAddress(peer, 50000));
        for (int i = 0; i < headers.length; i += 2) {
            request.header(headers[i], headers[i + 1]);
        }
        return new TrustedProxyHeaderTransformer(proxies).apply(request.build());
    }

    private static String client(ServerHttpRequest request) {
        return request.getRemoteAddress().getHostString();
    }

    @Test
    @DisplayName("with the list empty, forwarded headers are dropped and change nothing")
    void nobodyIsBelievedByDefault() {
        ServerHttpRequest request = from(List.of(""), "127.0.0.1", "X-Forwarded-For", "6.6.6.6",
                "X-Forwarded-Host", "caller.example", "X-Forwarded-Prefix", "/p", "Forwarded", "for=7.7.7.7");
        assertThat(client(request)).isEqualTo("127.0.0.1");
        assertThat(request.getURI().toString()).isEqualTo("http://gateway:8080/auth/health");
        assertThat(request.getHeaders().containsKey("X-Forwarded-For")).isFalse();
        assertThat(request.getHeaders().containsKey("Forwarded")).isFalse();
    }

    @Test
    @DisplayName("a trusted proxy is believed for the address it appended, not the ones the caller wrote")
    void theLastAddressIsTheOneBelieved() {
        ServerHttpRequest request = from(List.of("127.0.0.1", "10.0.0.0/8"), "10.1.2.3",
                "X-Forwarded-For", "6.6.6.6, 100.64.0.9, 127.0.0.1", "X-Forwarded-Proto", "https",
                "Forwarded", "for=7.7.7.7");
        assertThat(client(request)).isEqualTo("100.64.0.9");
        assertThat(request.getURI().getScheme()).isEqualTo("https");
    }

    @Test
    @DisplayName("a caller that is not the proxy is not believed, and a proxy that forwards nobody stays itself")
    void edges() {
        assertThat(client(from(List.of("127.0.0.1"), "172.18.0.1", "X-Forwarded-For", "6.6.6.6")))
                .isEqualTo("172.18.0.1");
        assertThat(client(from(List.of("127.0.0.1"), "127.0.0.1"))).isEqualTo("127.0.0.1");
        assertThat(client(from(List.of("127.0.0.1"), "127.0.0.1", "X-Forwarded-For", "127.0.0.1")))
                .isEqualTo("127.0.0.1");
    }

    @Test
    @DisplayName("a host name is not an address, and stops the gateway from starting")
    void hostNamesAreRefused() {
        assertThatThrownBy(() -> new TrustedProxyHeaderTransformer(List.of("proxy.example")))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
