package co.edu.konradlorenz.kapp.notification;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.JwtDecoder;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * The decoder this service checks tokens with is the shared one, with the issuer and audience checks of
 * {@code common} in it: nothing in the service builds a decoder of its own, which would leave them out.
 */
class TokenChecksTest extends AbstractNotificationTest {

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
