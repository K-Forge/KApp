package co.edu.konradlorenz.kapp.auth;

import co.edu.konradlorenz.kapp.auth.config.RegistrationProperties;
import co.edu.konradlorenz.kapp.auth.domain.Credential;
import co.edu.konradlorenz.kapp.auth.service.VerificationMailer;
import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.MediaType;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

/**
 * A log is read by more people than the accounts are: no e-mail address may be in it. Walks the
 * paths that used to write one - a refused sign-in of every kind, a registration, an account made
 * by an administrator, a password replaced or issued, roles set, an account deleted - and checks
 * that what was written names the account by its id, or by nothing.
 */
@ExtendWith(OutputCaptureExtension.class)
class NoEmailInLogsIntegrationTest extends AbstractAuthIntegrationTest {

    /** Every address in this test is under this word, so one search finds any that got out. */
    private static final String MARK = "nologs";

    private String adminToken() {
        return bearerFor("admin-1", "admin" + INSTITUTIONAL_DOMAIN, "ROLE_ADMIN");
    }

    private void login(String email, String password) throws Exception {
        mockMvc.perform(post("/auth/login").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"%s\",\"password\":\"%s\"}".formatted(email, password)));
    }

    @Test
    @DisplayName("refusals, registration, accounts made and changed by an administrator, and deletions write no address")
    void noAddressReachesTheLog(CapturedOutput output) throws Exception {
        // Sign-in refused: unknown address, wrong password, not confirmed yet, deactivated.
        login(MARK + ".unknown" + INSTITUTIONAL_DOMAIN, "SomePassword2026");
        seedCredential(MARK + ".wrong" + INSTITUTIONAL_DOMAIN, "RightPassword2026", List.of("ROLE_STUDENT"),
                Credential.Status.ACTIVE, true);
        login(MARK + ".wrong" + INSTITUTIONAL_DOMAIN, "WrongPassword2026");
        seedCredential(MARK + ".pending" + INSTITUTIONAL_DOMAIN, "RightPassword2026", List.of("ROLE_STUDENT"),
                Credential.Status.PENDING_VERIFICATION, false);
        login(MARK + ".pending" + INSTITUTIONAL_DOMAIN, "RightPassword2026");
        seedCredential(MARK + ".off" + INSTITUTIONAL_DOMAIN, "RightPassword2026", List.of("ROLE_STUDENT"),
                Credential.Status.SUSPENDED, true);
        login(MARK + ".off" + INSTITUTIONAL_DOMAIN, "RightPassword2026");

        // Registration.
        mockMvc.perform(post("/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"%s.new%s\",\"password\":\"ExamplePassword123\",\"firstName\":\"T\",\"lastName\":\"U\"}"
                        .formatted(MARK, INSTITUTIONAL_DOMAIN)));

        // An account made by an administrator: its temporary password refused at sign-in, then replaced.
        String created = mockMvc.perform(post("/auth/admin/accounts")
                        .header("Authorization", adminToken()).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"%s.made%s\",\"firstName\":\"Ana\",\"lastName\":\"Ruiz\",\"profileRole\":\"ROLE_PROFESSOR\"}"
                                .formatted(MARK, INSTITUTIONAL_DOMAIN)))
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        String temporary = JsonPath.read(created, "$.temporaryPassword");
        String userId = JsonPath.read(created, "$.userId");
        String made = MARK + ".made" + INSTITUTIONAL_DOMAIN;
        login(made, temporary);
        mockMvc.perform(post("/auth/password").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"%s\",\"currentPassword\":\"%s\",\"newPassword\":\"MyOwnPassword2026\"}"
                        .formatted(made, temporary)));

        // A new temporary password, roles set, the account deleted.
        mockMvc.perform(post("/auth/admin/accounts/{id}/temporary-password", userId)
                .header("Authorization", adminToken()));
        mockMvc.perform(put("/auth/admin/accounts/{id}/roles", userId)
                .header("Authorization", adminToken()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"profileRole\":\"ROLE_STAFF\",\"permissions\":[]}"));
        mockMvc.perform(delete("/auth/admin/accounts/{id}", userId).header("Authorization", adminToken()));

        assertThat(output.getAll()).as("what the service wrote while those paths ran").contains("account");
        assertThat(output.getAll().toLowerCase()).doesNotContain(MARK).doesNotContain(INSTITUTIONAL_DOMAIN);
    }

    @Test
    @DisplayName("the verification mail writes no address, with a relay that fails and with none")
    void theMailerWritesNoAddress(CapturedOutput output) {
        RegistrationProperties properties = new RegistrationProperties(
                List.of("konradlorenz.edu.co"), false, "https://kapp.example/verify", Duration.ofHours(1), "kapp@example.test", false);
        String recipient = MARK + ".mail" + INSTITUTIONAL_DOMAIN;

        // No relay configured: only that nothing was sent is logged, and nothing about who it is for.
        @SuppressWarnings("unchecked")
        ObjectProvider<JavaMailSender> none = mock(ObjectProvider.class);
        new VerificationMailer(none, properties, "", true).sendVerificationLink(recipient, "a-raw-token");

        // A relay whose failure names the recipient in its message: only the kind of failure is logged.
        JavaMailSender sender = mock(JavaMailSender.class);
        doThrow(new MailSendException("Mail server rejected " + recipient)).when(sender).send(any(org.springframework.mail.SimpleMailMessage.class));
        @SuppressWarnings("unchecked")
        ObjectProvider<JavaMailSender> relay = mock(ObjectProvider.class);
        when(relay.getIfAvailable()).thenReturn(sender);
        when(relay.getObject()).thenReturn(sender);
        new VerificationMailer(relay, properties, "relay.example.test", true).sendVerificationLink(recipient, "a-raw-token");

        assertThat(output.getAll().toLowerCase()).doesNotContain(MARK).doesNotContain(INSTITUTIONAL_DOMAIN);
    }
}
