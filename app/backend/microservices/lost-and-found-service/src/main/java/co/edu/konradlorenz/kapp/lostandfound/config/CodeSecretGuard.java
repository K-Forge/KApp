package co.edu.konradlorenz.kapp.lostandfound.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;

import java.security.SecureRandom;
import java.util.HexFormat;

/**
 * Codes are eight characters, so a bare hash of one could be guessed offline: they are stored under an
 * HMAC with a secret only the server knows. There is no default secret anywhere in the repository. The
 * service does not start without one, except in the {@code local} profile, where it makes a random
 * secret for that run (codes issued before a restart then stop working, which is fine on a laptop).
 */
@Configuration
public class CodeSecretGuard {

    static final int MIN_LENGTH = 32;

    @Bean
    public CodeSecret codeSecret(CodeProperties properties, Environment environment) {
        String secret = properties.secret();
        if (secret == null || secret.isBlank()) {
            if (environment.acceptsProfiles(Profiles.of("local"))) {
                byte[] random = new byte[32];
                new SecureRandom().nextBytes(random);
                return new CodeSecret(HexFormat.of().formatHex(random));
            }
            throw new IllegalStateException(
                    "KAPP_LOST_AND_FOUND_CODE_SECRET is not set. Codes are stored under a keyed hash and the "
                            + "service will not start without its secret (only the 'local' profile makes its own).");
        }
        if (secret.length() < MIN_LENGTH) {
            throw new IllegalStateException(
                    "KAPP_LOST_AND_FOUND_CODE_SECRET is shorter than " + MIN_LENGTH + " characters.");
        }
        return new CodeSecret(secret);
    }

    /** The secret, kept apart from the properties so that nothing prints it by accident. */
    public record CodeSecret(String value) {
        @Override
        public String toString() {
            return "CodeSecret[***]";
        }
    }
}
