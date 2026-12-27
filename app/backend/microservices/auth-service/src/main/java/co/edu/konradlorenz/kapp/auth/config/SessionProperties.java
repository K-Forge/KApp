package co.edu.konradlorenz.kapp.auth.config;

import co.edu.konradlorenz.kapp.auth.domain.RefreshToken;
import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * How long a refresh token lasts when it is not used, by client. Each renewal starts the count
 * again, so a session ends only when it goes unused this long, or is revoked.
 *
 * @param appTtl    the apps: a person who opens KApp at least once a month never signs in again
 * @param portalTtl the admin portal: a working day
 * @param reuseGrace how long after a renewal the token it used up may be sent again, while the one it returned is
 *                   unused: the answer was lost on the way. Zero turns it off
 * @param renewalsPerMinute renewals one session may ask for in a minute
 */
@ConfigurationProperties(prefix = "kapp.auth.sessions")
public record SessionProperties(Duration appTtl, Duration portalTtl, Duration reuseGrace,
                                Integer renewalsPerMinute) {

    public SessionProperties {
        appTtl = appTtl == null ? Duration.ofDays(30) : appTtl;
        portalTtl = portalTtl == null ? Duration.ofHours(12) : portalTtl;
        reuseGrace = reuseGrace == null ? Duration.ofSeconds(30) : reuseGrace;
        renewalsPerMinute = renewalsPerMinute == null ? 10 : renewalsPerMinute;
    }

    public Duration ttlFor(RefreshToken.Client client) {
        return switch (client) {
            case APP -> appTtl;
            case PORTAL -> portalTtl;
        };
    }
}
