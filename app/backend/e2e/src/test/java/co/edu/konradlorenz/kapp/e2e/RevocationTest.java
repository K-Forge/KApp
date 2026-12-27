package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.Test;

/**
 * What happens to a session that was already issued when a permission is taken away, or the account is deactivated or
 * deleted: it cannot be renewed with what it had, and the access token it holds stops at its own expiry. An access
 * token is checked by its signature and dates and nothing is asked of anybody, so the second is measured, not assumed:
 * with `KAPP_E2E_MEASURE_EXPIRY=true` (a CI step that runs auth-service with a one-minute token) the old tokens are
 * tried until they are refused, and the seconds are printed.
 */
class RevocationTest {

    private static final String REPORT = "RevocationTest ";

    /** One person, what was done to them, and a read their old token was let into. */
    private record Case(String name, Session old, String read) {}

    @Test
    void aSessionThatLostItsRightsIsNotRenewedWithThemAndItsOldTokenStopsAtItsExpiry() throws Exception {
        Stack.awaitReady();
        Session admin = Api.signIn("administrativo");

        // The test sign-in makes an account for whoever types a name: three new ones, so nothing else is touched.
        String run = Long.toString(System.currentTimeMillis(), 36);
        Session desk = Api.signIn("revocado" + run);
        setRoles(admin, desk, "[\"ROLE_RECEPTION\"]", "ROLE_STAFF");
        desk = Api.signIn("revocado" + run);
        Session suspended = Api.signIn("suspendido" + run);
        Session deleted = Api.signIn("borrado" + run);

        List<Case> cases = List.of(
                new Case("permission removed", desk, "/api/lost-and-found/reception/items"),
                new Case("account deactivated", suspended, "/api/users/me"),
                new Case("account deleted", deleted, "/api/notifications/me"));
        for (Case c : cases) {
            Api.expect(Api.get(c.read(), c.old().accessToken()), 200, "reading before anything is taken away: " + c.name());
        }

        Instant changed = Instant.now();
        setRoles(admin, desk, "[]", "ROLE_STAFF");
        Api.expect(Api.send("PATCH", "/api/users/" + suspended.userId() + "/status", admin.accessToken(), "{\"active\":false}"),
                200, "deactivating an account");
        Api.expect(Api.delete("/auth/admin/accounts/" + deleted.userId(), admin.accessToken()), 204, "deleting an account");

        // Renewing: the permission is not in the new token, and the other two are not renewed at all.
        Answer renewed = Api.refresh(desk.refreshToken());
        if (renewed.status() == 200) {
            assertFalse(Api.session(renewed).has("ROLE_RECEPTION"), "a renewed session still holds the removed permission");
        }
        for (Session gone : List.of(suspended, deleted)) {
            int status = Api.refresh(gone.refreshToken()).status();
            assertTrue(status == 401 || status == 403, "renewing answered " + status);
        }

        for (Case c : cases) {
            var claims = new ObjectMapper().readTree(Base64.getUrlDecoder().decode(c.old().accessToken().split("\\.")[1]));
            System.out.println(REPORT + c.name() + ": the issued token lasts " + (claims.path("exp").asLong() - claims.path("iat").asLong()) + " s");
        }
        if (!"true".equals(System.getenv("KAPP_E2E_MEASURE_EXPIRY"))) {
            return;
        }
        List<Case> open = new ArrayList<>(cases);
        for (int i = 0; i < 90 && !open.isEmpty(); i++) {
            for (Case c : List.copyOf(open)) {
                if (Api.get(c.read(), c.old().accessToken()).status() == 401) {
                    long expiry = new ObjectMapper().readTree(Base64.getUrlDecoder().decode(c.old().accessToken().split("\\.")[1]))
                            .path("exp").asLong();
                    System.out.println(REPORT + c.name() + ": the old token was refused " + (Instant.now().getEpochSecond() - changed.getEpochSecond())
                            + " s after the change, " + (Instant.now().getEpochSecond() - expiry) + " s after its expiry");
                    assertTrue(Instant.now().getEpochSecond() - expiry <= 90, "an old token outlived its expiry by more than the allowed clock skew");
                    open.remove(c);
                }
            }
            Thread.sleep(5000);
        }
        assertTrue(open.isEmpty(), open.size() + " old token(s) were still accepted after the wait");
    }

    private static void setRoles(Session admin, Session of, String permissions, String profileRole) {
        Api.expect(Api.put("/auth/admin/accounts/" + of.userId() + "/roles", admin.accessToken(),
                "{\"profileRole\":\"" + profileRole + "\",\"permissions\":" + permissions + "}"), 200, "setting roles");
    }
}
