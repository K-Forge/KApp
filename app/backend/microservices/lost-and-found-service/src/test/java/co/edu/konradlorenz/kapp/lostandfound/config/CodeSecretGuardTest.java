package co.edu.konradlorenz.kapp.lostandfound.config;

import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CodeSecretGuardTest {

    private final CodeSecretGuard guard = new CodeSecretGuard();

    private static CodeProperties withSecret(String secret) {
        return new CodeProperties(secret, null, null, 0, null, 0, null);
    }

    @Test
    void doesNotStartWithoutASecretOutsideTheLocalProfile() {
        assertThatThrownBy(() -> guard.codeSecret(withSecret(""), new MockEnvironment()))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> guard.codeSecret(withSecret(null), new MockEnvironment().withProperty("x", "y")))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    void refusesAShortSecretEvenLocally() {
        MockEnvironment local = new MockEnvironment();
        local.setActiveProfiles("local");
        assertThatThrownBy(() -> guard.codeSecret(withSecret("too-short"), local))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    void theLocalProfileMakesItsOwnRandomSecret() {
        MockEnvironment local = new MockEnvironment();
        local.setActiveProfiles("local");
        var one = guard.codeSecret(withSecret(""), local);
        var two = guard.codeSecret(withSecret(""), local);
        assertThat(one.value()).hasSizeGreaterThanOrEqualTo(32).isNotEqualTo(two.value());
    }

    @Test
    void theSecretNeverShowsInAString() {
        var secret = new CodeSecretGuard.CodeSecret("a".repeat(40));
        assertThat(secret.toString()).doesNotContain("aaaa");
    }

    @Test
    void thePropertiesNeverShowTheSecret() {
        String secret = "s3cr3t-".repeat(8);
        assertThat(withSecret(secret).toString()).doesNotContain("s3cr3t").contains("***");
    }
}
