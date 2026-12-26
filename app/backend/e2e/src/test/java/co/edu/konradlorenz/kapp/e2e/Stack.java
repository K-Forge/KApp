package co.edu.konradlorenz.kapp.e2e;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;

/**
 * Where the stack is and whether it is up. The addresses are the compose file's own defaults; the variables
 * only exist so a person can point the journeys at a stack running on other ports.
 */
final class Stack {

    static final String GATEWAY = env("KAPP_E2E_GATEWAY", "http://localhost:8080");
    /** The fake OIDC server's issuer address, as the services accept it in `KAPP_MICROSOFT_ISSUERS`. */
    static final String OIDC = env("KAPP_E2E_OIDC", "http://localhost:8090/kapp");

    private static volatile boolean ready;

    private Stack() {}

    private static String env(String name, String fallback) {
        String value = System.getenv(name);
        return value == null || value.isBlank() ? fallback : value.replaceAll("/+$", "");
    }

    /**
     * Waits for the gateway and for auth-service behind it, with a deadline: a stack that is not up fails the run
     * with a sentence, it does not hang it. `compose up --wait` has already waited for the health checks; this is
     * the same question asked from where a client asks it.
     */
    static synchronized void awaitReady() {
        if (ready) {
            return;
        }
        HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
        Instant deadline = Instant.now().plus(Duration.ofMinutes(3));
        String last = "no answer yet";
        while (Instant.now().isBefore(deadline)) {
            try {
                HttpResponse<Void> health = http.send(
                        HttpRequest.newBuilder(URI.create(GATEWAY + "/auth/health")).timeout(Duration.ofSeconds(5)).build(),
                        HttpResponse.BodyHandlers.discarding());
                if (health.statusCode() == 200) {
                    HttpResponse<Void> oidc = http.send(
                            HttpRequest.newBuilder(URI.create(OIDC + "/.well-known/openid-configuration"))
                                    .timeout(Duration.ofSeconds(5)).build(),
                            HttpResponse.BodyHandlers.discarding());
                    if (oidc.statusCode() == 200) {
                        ready = true;
                        return;
                    }
                    last = "the test sign-in server answered " + oidc.statusCode();
                } else {
                    last = "the gateway answered " + health.statusCode() + " on /auth/health";
                }
            } catch (Exception e) {
                last = "could not connect (" + e.getClass().getSimpleName() + ")";
            }
            try {
                Thread.sleep(3000);
            } catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException("Interrupted while waiting for the stack", interrupted);
            }
        }
        throw new IllegalStateException("The stack was not ready after 3 minutes: " + last
                + ". Is it up? See app/backend/e2e/README.md.");
    }
}
