package co.edu.konradlorenz.kapp.auth.jwt;

import co.edu.konradlorenz.kapp.common.security.KappTokens;
import com.nimbusds.jwt.SignedJWT;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class JwtIssuerTest {

    private static JwtIssuer issuer(JwtProperties properties) {
        return new JwtIssuer(new RsaKeyProvider(properties), properties);
    }

    @Test
    @DisplayName("a token carries the issuer and the audience every service checks for")
    void tokensCarryTheDefaultIssuerAndAudience() throws Exception {
        JwtIssuer issuer = issuer(new JwtProperties(null, null, null, null, null, null));

        SignedJWT jwt = SignedJWT.parse(issuer.issue("u1", "a@b.c", List.of("ROLE_STUDENT")).accessToken());

        assertThat(jwt.getJWTClaimsSet().getIssuer()).isEqualTo(KappTokens.DEFAULT_ISSUER);
        assertThat(jwt.getJWTClaimsSet().getAudience()).containsExactly(KappTokens.DEFAULT_AUDIENCE);
    }

    @Test
    @DisplayName("a visitor's token carries them too")
    void visitorTokensCarryThemToo() throws Exception {
        JwtIssuer issuer = issuer(new JwtProperties(null, null, null, null, "https://x.example", "other"));

        SignedJWT jwt = SignedJWT.parse(
                issuer.issue("v1", null, List.of("ROLE_GUEST"), Duration.ofHours(24)).accessToken());

        assertThat(jwt.getJWTClaimsSet().getIssuer()).isEqualTo("https://x.example");
        assertThat(jwt.getJWTClaimsSet().getAudience()).containsExactly("other");
    }
}
