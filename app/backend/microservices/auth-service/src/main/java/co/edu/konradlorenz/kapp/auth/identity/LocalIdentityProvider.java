package co.edu.konradlorenz.kapp.auth.identity;

import co.edu.konradlorenz.kapp.auth.domain.Credential;
import co.edu.konradlorenz.kapp.auth.domain.CredentialRepository;
import co.edu.konradlorenz.kapp.auth.error.PasswordChangeRequiredException;
import co.edu.konradlorenz.kapp.auth.error.RoleNotAllowedException;
import co.edu.konradlorenz.kapp.common.error.InvalidCredentialsException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

/**
 * Verifies a password against the BCrypt hash this service stores itself.
 *
 * <p>The only class in the service that knows a password hash exists. It serves development, CI
 * and the mocks, behind the local sign-in flag; members of the university sign in through
 * {@link EntraIdAdapter} beside it, with a {@link IdentityAssertion.MicrosoftIdToken}.
 *
 * <h2>Failure modes are deliberately uneven, and deliberately so in one direction only</h2>
 * Unknown account, wrong password and suspended account all raise the same
 * {@link InvalidCredentialsException} with the same message, so the endpoint cannot be
 * used to enumerate which university addresses have accounts.
 *
 * <p>An unverified address is the documented exception: the contract requires HTTP 403
 * there so clients can route the user to the "resend verification" screen. That is a
 * narrow account oracle, accepted knowingly - it only speaks to someone who already knows
 * the password, which is the harder half.
 *
 * <p>A temporary password an administrator issued is the second: also 403, with an issue for
 * {@code newPassword}, so the client asks for one. It too speaks only to whoever holds the
 * password. Past its expiry it is just a wrong password.
 */
@Component
public class LocalIdentityProvider implements IdentityProviderPort {

    private static final Logger log = LoggerFactory.getLogger(LocalIdentityProvider.class);

    public static final String PROVIDER_ID = "local";

    /**
     * A real BCrypt hash of a random value, verified against when no account matches.
     * Without this, a request for an unknown e-mail returns noticeably faster than one
     * for a known e-mail with a wrong password, and that timing difference is itself an
     * account oracle.
     */
    private static final String DUMMY_HASH =
            "$2a$12$C6UzMDM.H6dfI/f/IKcEe.3PjPYFCkPFHU8b0aVEUOsHZQGkGpuHy";

    private final CredentialRepository credentials;
    private final PasswordEncoder passwordEncoder;

    public LocalIdentityProvider(CredentialRepository credentials, PasswordEncoder passwordEncoder) {
        this.credentials = credentials;
        this.passwordEncoder = passwordEncoder;
    }

    @Override
    public String providerId() {
        return PROVIDER_ID;
    }

    @Override
    public boolean supports(IdentityAssertion assertion) {
        return assertion instanceof IdentityAssertion.Password;
    }

    @Override
    public AuthenticatedIdentity authenticate(IdentityAssertion assertion) {
        if (!(assertion instanceof IdentityAssertion.Password password)) {
            throw new IllegalArgumentException(
                    "LocalIdentityProvider only handles password assertions");
        }

        Credential credential = verify(password.email(), password.rawPassword());
        requireAllowedRole(credential, password.allowedRoles());
        if (credential.mustChangePassword()) {
            log.info("Sign-in refused for account {}: the password is temporary", credential.userId());
            throw new PasswordChangeRequiredException();
        }
        return new AuthenticatedIdentity(
                credential.userId(), credential.email(), credential.roles(),
                credential.emailVerified());
    }

    /**
     * Refuses an account the client does not take - the admin portal takes administrators -
     * before a temporary password is offered for replacing. Empty means any account.
     */
    public void requireAllowedRole(Credential credential, List<String> allowedRoles) {
        if (allowedRoles.isEmpty() || credential.roles().stream().anyMatch(allowedRoles::contains)) {
            return;
        }
        log.info("Sign-in refused for account {}: roles {} are none of {}", credential.userId(), credential.roles(), allowedRoles);
        throw new RoleNotAllowedException();
    }

    /**
     * The account this e-mail and password open, checked as sign-in checks them - the same
     * timing whether or not the address is known, the same answer for a wrong password and a
     * suspended account - but without refusing a temporary password, which is what replacing
     * one needs. An expired temporary password is refused here: it proves nothing any more.
     */
    public Credential verify(String rawEmail, String rawPassword) {
        String email = normalise(rawEmail);
        Optional<Credential> found = credentials.findByEmailIgnoreCase(email);

        // Always run a BCrypt comparison, even when nothing matched, so the response time
        // does not reveal whether the address is known.
        String hash = found.map(Credential::passwordHash).orElse(DUMMY_HASH);
        boolean passwordMatches =
                passwordEncoder.matches(rawPassword, hash == null ? DUMMY_HASH : hash);

        if (found.isEmpty() || !passwordMatches) {
            // Logged with the reason, returned without it.
            log.info("Failed sign-in: account known={}, passwordMatches={}", found.isPresent(), passwordMatches);
            throw new InvalidCredentialsException();
        }

        Credential credential = found.get();

        // Gates on status, not on emailVerified. The two answer different questions and
        // an account can legitimately be ACTIVE with an unproven address when the
        // deployment does not require verification.
        if (credential.status() == Credential.Status.PENDING_VERIFICATION) {
            log.info("Sign-in refused for account {}: address not confirmed yet", credential.userId());
            throw new AccessDeniedException("E-mail address has not been confirmed");
        }
        if (!credential.canSignIn()) {
            log.info("Sign-in refused for account {}: status={}", credential.userId(), credential.status());
            throw new InvalidCredentialsException();
        }
        if (credential.temporaryPasswordExpired(Instant.now())) {
            log.info("Sign-in refused for account {}: the temporary password expired at {}",
                    credential.userId(), credential.temporaryPasswordExpiresAt());
            throw new InvalidCredentialsException();
        }
        return credential;
    }

    private static String normalise(String email) {
        return email == null ? "" : email.trim().toLowerCase();
    }
}
