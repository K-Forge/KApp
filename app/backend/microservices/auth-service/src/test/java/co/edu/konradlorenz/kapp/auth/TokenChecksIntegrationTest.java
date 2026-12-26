package co.edu.konradlorenz.kapp.auth;

import co.edu.konradlorenz.kapp.auth.client.UserProfileClient;
import co.edu.konradlorenz.kapp.auth.jwt.RsaKeyProvider;
import co.edu.konradlorenz.kapp.auth.service.VerificationMailer;
import co.edu.konradlorenz.kapp.common.security.KappTokens;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.io.IOException;
import java.net.ServerSocket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * What the real decoder does with a token, against a route only an administrator may use.
 *
 * <p>Unlike the rest of the suite this one does not replace the {@code JwtDecoder}: the service listens on a
 * port and fetches its own JWKS over HTTP, so the decoder under test is the one a server runs. Tokens are
 * signed with the service's own key, so the only thing that differs between them is what they say about who
 * issued them and for whom.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.DEFINED_PORT)
@Testcontainers
@TestPropertySource(properties = "kapp.internal.token=test-internal-token")
class TokenChecksIntegrationTest {

    private static final int PORT = freePort();
    private static final String ADMIN_ROUTE = "/auth/admin/visitor-passes";

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @DynamicPropertySource
    static void port(DynamicPropertyRegistry registry) {
        registry.add("server.port", () -> PORT);
        registry.add("spring.security.oauth2.resourceserver.jwt.jwk-set-uri",
                () -> "http://localhost:" + PORT + "/.well-known/jwks.json");
    }

    @MockitoBean
    private UserProfileClient userProfileClient;

    @MockitoBean
    private VerificationMailer verificationMailer;

    @Autowired
    private RsaKeyProvider keys;

    private final HttpClient http = HttpClient.newHttpClient();

    @Test
    @DisplayName("the issuer and audience the service signs with open an administrator route")
    void theNormalTokenPasses() throws Exception {
        assertThat(statusFor(KappTokens.DEFAULT_ISSUER, List.of(KappTokens.DEFAULT_AUDIENCE))).isEqualTo(200);
    }

    @Test
    @DisplayName("a token with no audience still passes, for the ones issued before audiences")
    void noAudiencePasses() throws Exception {
        assertThat(statusFor(KappTokens.DEFAULT_ISSUER, null)).isEqualTo(200);
    }

    @Test
    @DisplayName("another issuer, no issuer, and another audience are refused with 401")
    void anotherIssuerOrAudienceIsRefused() throws Exception {
        assertThat(statusFor("https://other.example", List.of(KappTokens.DEFAULT_AUDIENCE))).isEqualTo(401);
        assertThat(statusFor(null, List.of(KappTokens.DEFAULT_AUDIENCE))).isEqualTo(401);
        assertThat(statusFor(KappTokens.DEFAULT_ISSUER, List.of("other"))).isEqualTo(401);
    }

    private int statusFor(String issuer, List<String> audience) throws Exception {
        Instant now = Instant.now();
        JWTClaimsSet.Builder claims = new JWTClaimsSet.Builder()
                .subject("admin-1")
                .issueTime(Date.from(now))
                .expirationTime(Date.from(now.plusSeconds(300)))
                .claim("roles", List.of("ROLE_ADMIN"));
        if (issuer != null) {
            claims.issuer(issuer);
        }
        if (audience != null) {
            claims.audience(audience);
        }
        SignedJWT jwt = new SignedJWT(
                new JWSHeader.Builder(JWSAlgorithm.RS256).keyID(keys.signingKey().getKeyID()).build(),
                claims.build());
        jwt.sign(new RSASSASigner(keys.signingKey()));

        HttpResponse<Void> response = http.send(
                HttpRequest.newBuilder(URI.create("http://localhost:" + PORT + ADMIN_ROUTE))
                        .header("Authorization", "Bearer " + jwt.serialize()).GET().build(),
                HttpResponse.BodyHandlers.discarding());
        return response.statusCode();
    }

    private static int freePort() {
        try (ServerSocket socket = new ServerSocket(0)) {
            return socket.getLocalPort();
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }
}
