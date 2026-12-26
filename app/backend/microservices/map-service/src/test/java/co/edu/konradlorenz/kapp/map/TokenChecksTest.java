package co.edu.konradlorenz.kapp.map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.ApplicationContext;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.test.context.TestPropertySource;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * The decoder this service checks tokens with is the shared one, with the issuer and audience checks of
 * {@code common} in it: nothing in the service builds a decoder of its own, which would leave them out.
 */
@SpringBootTest
@Testcontainers
@TestPropertySource(properties = {"kapp.map.survey-seed=false"})
class TokenChecksTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("tokens are decoded by the shared decoder, with the issuer and audience checks")
    void theSharedDecoderChecksIssuerAndAudience() {
        assertThat(context.getBeansOfType(JwtDecoder.class)).containsOnlyKeys("jwtDecoderByJwkKeySetUri");
        assertThat(context.getBeansOfType(OAuth2TokenValidator.class))
                .containsKeys("kappIssuerValidator", "kappAudienceValidator");
    }
}
