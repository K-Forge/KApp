package co.edu.konradlorenz.kapp.lostandfound.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * The rules of the one-time codes (the contract's "One-time codes"). The secret has no default: it
 * comes from {@code KAPP_LOST_AND_FOUND_CODE_SECRET}, and {@link CodeSecretGuard} refuses to start
 * the service without one outside the {@code local} profile.
 */
@ConfigurationProperties("kapp.lost-and-found.codes")
public record CodeProperties(
        String secret,
        Duration handInTtl,
        Duration deliveryTtl,
        int handInAttempts,
        Duration handInWindow,
        int deliveryAttempts,
        Duration deliveryWindow) {

    public CodeProperties {
        handInTtl = handInTtl == null ? Duration.ofMinutes(15) : handInTtl;
        deliveryTtl = deliveryTtl == null ? Duration.ofMinutes(10) : deliveryTtl;
        handInAttempts = handInAttempts == 0 ? 5 : handInAttempts;
        handInWindow = handInWindow == null ? Duration.ofMinutes(15) : handInWindow;
        deliveryAttempts = deliveryAttempts == 0 ? 10 : deliveryAttempts;
        deliveryWindow = deliveryWindow == null ? Duration.ofMinutes(10) : deliveryWindow;
    }

    /** Without the secret: a properties object ends up in logs and in the context's failure reports. */
    @Override
    public String toString() {
        return "CodeProperties[secret=***, handInTtl=" + handInTtl + ", deliveryTtl=" + deliveryTtl
                + ", handInAttempts=" + handInAttempts + ", handInWindow=" + handInWindow
                + ", deliveryAttempts=" + deliveryAttempts + ", deliveryWindow=" + deliveryWindow + "]";
    }
}
