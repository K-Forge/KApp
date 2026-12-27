package co.edu.konradlorenz.kapp.gateway.filter;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code kapp.rate-limit}: attempts a minute unless it says otherwise. The limits per address are wide where a
 * whole campus, behind one address, does the same thing at the start of a class.
 *
 * @param authAttemptsPerMinute  passwords: sign-in, replacing one, registering, resending the verification
 * @param visitorPerAddress      redemptions of a visitor pass from one address
 * @param visitorPerCode         redemptions of one pass
 * @param visitorTotal           redemptions from everybody: the only total, because only a code can be guessed
 * @param microsoftPerAddress    sign-ins with Microsoft from one address
 * @param refreshPerAddress      renewals from one address
 * @param concurrent             these requests in flight at once, from everybody
 */
@ConfigurationProperties("kapp.rate-limit")
public record RateLimits(
        @DefaultValue("10") int authAttemptsPerMinute,
        @DefaultValue("30") int visitorPerAddress,
        @DefaultValue("5") int visitorPerCode,
        @DefaultValue("120") int visitorTotal,
        @DefaultValue("120") int microsoftPerAddress,
        @DefaultValue("600") int refreshPerAddress,
        @DefaultValue("100") int concurrent) {
}
