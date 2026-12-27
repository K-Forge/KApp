package co.edu.konradlorenz.kapp.auth.service;

import co.edu.konradlorenz.kapp.auth.config.RegistrationProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;

/**
 * Delivers the verification link.
 *
 * <p>The university has not provisioned a mailbox yet, so {@code SPRING_MAIL_HOST} is blank on
 * every developer laptop. With no relay nothing is sent, and the log says only that: the link holds
 * a token, and a log is read by more people than a mailbox. A developer who needs the link turns on
 * {@code kapp.auth.log-verification-link}, which works only while password sign-in is on too.
 *
 * <p>Sending is best effort by design. A relay that is down must not turn a successful
 * registration into a failed one - the account exists, and
 * {@code POST /auth/verify/resend} is the recovery path.
 */
@Component
public class VerificationMailer {

    private static final Logger log = LoggerFactory.getLogger(VerificationMailer.class);

    private final ObjectProvider<JavaMailSender> mailSender;
    private final RegistrationProperties properties;
    private final String mailHost;
    private final boolean localSignIn;

    public VerificationMailer(ObjectProvider<JavaMailSender> mailSender,
                              RegistrationProperties properties,
                              @Value("${spring.mail.host:}") String mailHost,
                              @Value("${kapp.auth.local-sign-in.enabled:false}") boolean localSignIn) {
        this.mailSender = mailSender;
        this.properties = properties;
        this.mailHost = mailHost;
        this.localSignIn = localSignIn;
    }

    /**
     * @param email    where the link goes
     * @param rawToken the token itself. This is the only place it exists outside the
     *                 response to the request that minted it - the database holds a
     *                 SHA-256 hash of it and nothing else.
     */
    public void sendVerificationLink(String email, String rawToken) {
        String link = properties.verificationLinkBase()
                + (properties.verificationLinkBase().contains("?") ? "&" : "?")
                + "token=" + URLEncoder.encode(rawToken, StandardCharsets.UTF_8);

        if (!hasRelay()) {
            if (properties.logVerificationLink() && localSignIn) {
                log.info("""
                        No SMTP relay configured (spring.mail.host is blank), so the verification \
                        e-mail was not sent. Use this link to confirm the address: {}""",
                        link);
            } else {
                log.info("No SMTP relay configured (spring.mail.host is blank), so the verification e-mail was not sent");
            }
            return;
        }

        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(properties.mailFrom());
            message.setTo(email);
            message.setSubject("Confirma tu correo - KApp Konrad Lorenz");
            message.setText("""
                    Hola,

                    Confirma tu correo para activar tu cuenta de KApp:

                    %s

                    Si no creaste esta cuenta, ignora este mensaje.

                    K-Forge - Fundacion Universitaria Konrad Lorenz""".formatted(link));
            mailSender.getObject().send(message);
            log.info("Verification e-mail sent");
        } catch (Exception e) {
            // Never fails the registration that triggered it. The account exists and
            // /auth/verify/resend is the way back.
            // Only the kind of failure: a mail exception's message can carry the recipient.
            log.error("Could not send the verification e-mail: {}", e.getClass().getSimpleName());
        }
    }

    public boolean hasRelay() {
        return mailHost != null && !mailHost.isBlank() && mailSender.getIfAvailable() != null;
    }
}
