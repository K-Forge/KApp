package co.edu.konradlorenz.kapp.common.security;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jwt.Jwt;

import static org.assertj.core.api.Assertions.assertThat;

class KappTokensTest {

    private static Jwt token(Map<String, Object> claims) {
        Jwt.Builder builder = Jwt.withTokenValue("t").header("alg", "RS256").subject("u")
                .issuedAt(Instant.now()).expiresAt(Instant.now().plusSeconds(60));
        claims.forEach(builder::claim);
        return builder.build();
    }

    private static boolean accepts(OAuth2TokenValidator<Jwt> validator, Map<String, Object> claims) {
        return !validator.validate(token(claims)).hasErrors();
    }

    @Test
    @DisplayName("the issuer must be the expected one: another one and none are refused")
    void issuer() {
        OAuth2TokenValidator<Jwt> validator = KappTokens.issuer(KappTokens.DEFAULT_ISSUER);

        assertThat(accepts(validator, Map.of("iss", KappTokens.DEFAULT_ISSUER))).isTrue();
        assertThat(accepts(validator, Map.of("iss", "https://other.example"))).isFalse();
        assertThat(accepts(validator, Map.of())).isFalse();
    }

    @Test
    @DisplayName("an audience that is named must include the expected one; one that is not named is accepted")
    void audience() {
        OAuth2TokenValidator<Jwt> validator = KappTokens.audience(KappTokens.DEFAULT_AUDIENCE);

        assertThat(accepts(validator, Map.of("aud", List.of("kapp")))).isTrue();
        assertThat(accepts(validator, Map.of("aud", List.of("other", "kapp")))).isTrue();
        assertThat(accepts(validator, Map.of("aud", List.of("other")))).isFalse();
        assertThat(accepts(validator, Map.of())).isTrue();
    }

    @Test
    @DisplayName("a blank issuer or audience is the same as none: the defaults apply")
    void blankMeansTheDefault() {
        assertThat(accepts(KappTokens.issuer(""), Map.of("iss", KappTokens.DEFAULT_ISSUER))).isTrue();
        assertThat(accepts(KappTokens.issuer("  "), Map.of("iss", "https://other.example"))).isFalse();
        assertThat(accepts(KappTokens.audience(""), Map.of("aud", List.of(KappTokens.DEFAULT_AUDIENCE)))).isTrue();
        assertThat(accepts(KappTokens.audience(null), Map.of("aud", List.of("other")))).isFalse();
    }
}
