package co.edu.konradlorenz.kapp.auth;

import co.edu.konradlorenz.kapp.auth.config.RegistrationProperties;
import co.edu.konradlorenz.kapp.auth.service.VerificationMailer;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.mail.javamail.JavaMailSender;

import java.time.Duration;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

/** With no SMTP relay the token reaches the log only when a developer asked for it, twice over. */
@ExtendWith(OutputCaptureExtension.class)
class VerificationMailerLogTest {

    private static final String TOKEN = "a-token-that-must-not-be-written";

    @SuppressWarnings("unchecked")
    private static void send(boolean logLink, boolean localSignIn) {
        RegistrationProperties properties = new RegistrationProperties(
                List.of("konradlorenz.edu.co"), false, "https://kapp.example/verify", Duration.ofHours(1), "kapp@example.test", logLink);
        ObjectProvider<JavaMailSender> none = mock(ObjectProvider.class);
        new VerificationMailer(none, properties, "", localSignIn).sendVerificationLink("someone@example.test", TOKEN);
    }

    @ParameterizedTest(name = "property {0}, password sign-in {1}")
    @CsvSource({"false,false", "false,true", "true,false"})
    @DisplayName("no token, link or address is written, only that nothing was sent")
    void theTokenIsNotWritten(boolean logLink, boolean localSignIn, CapturedOutput output) {
        send(logLink, localSignIn);

        assertThat(output.getAll()).contains("was not sent")
                .doesNotContain(TOKEN).doesNotContain("kapp.example").doesNotContain("someone@");
    }

    @ParameterizedTest(name = "property {0}, password sign-in {1}")
    @CsvSource({"true,true"})
    @DisplayName("a developer who turns both on gets the link")
    void theDeveloperGetsTheLink(boolean logLink, boolean localSignIn, CapturedOutput output) {
        send(logLink, localSignIn);

        assertThat(output.getAll()).contains(TOKEN);
    }
}
