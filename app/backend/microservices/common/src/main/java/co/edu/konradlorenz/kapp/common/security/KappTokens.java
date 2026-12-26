package co.edu.konradlorenz.kapp.common.security;

import java.util.List;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtIssuerValidator;

/**
 * What an access token must say about who issued it and for whom, besides its signature and its expiry.
 *
 * <p>The defaults are the ones {@code auth-service} signs with, written once, here: a service that is not told
 * anything checks for exactly what an auth-service that is not told anything issues.
 */
public final class KappTokens {

    /** The {@code iss} of every token auth-service issues, unless {@code KAPP_JWT_ISSUER} says another. */
    public static final String DEFAULT_ISSUER = "https://kapp.konradlorenz.edu.co";

    /** The {@code aud} of every token auth-service issues, unless {@code KAPP_JWT_AUDIENCE} says another. */
    public static final String DEFAULT_AUDIENCE = "kapp";

    private KappTokens() {}

    /**
     * Refuses a token whose issuer is not {@code issuer}, and one with no issuer at all. A blank {@code issuer} is
     * the same as none given, as it is for auth-service: both then use {@link #DEFAULT_ISSUER}.
     */
    public static OAuth2TokenValidator<Jwt> issuer(String issuer) {
        return new JwtIssuerValidator(orDefault(issuer, DEFAULT_ISSUER));
    }

    /**
     * Refuses a token that names an audience and not {@code audience}. A token that names none is accepted, for the
     * tokens issued before audiences were: requiring one waits until they have expired.
     */
    public static OAuth2TokenValidator<Jwt> audience(String audience) {
        String expected = orDefault(audience, DEFAULT_AUDIENCE);
        return jwt -> {
            List<String> named = jwt.getAudience();
            if (named == null || named.isEmpty() || named.contains(expected)) {
                return OAuth2TokenValidatorResult.success();
            }
            return OAuth2TokenValidatorResult.failure(
                    new OAuth2Error("invalid_token", "The token is meant for another audience", null));
        };
    }

    private static String orDefault(String value, String fallback) {
        return value == null || value.isBlank() ? fallback : value;
    }
}
