package co.edu.konradlorenz.kapp.e2e;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.CookieManager;
import java.net.URI;
import java.net.URLDecoder;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Duration;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import java.util.StringJoiner;

/**
 * What a client does against the test sign-in server, without a browser: the authorization code flow with
 * PKCE. It asks for the login page, "types" a user name in it (the page's own form, posted back), reads the
 * code off the redirect without following it, and swaps the code for the ID token with the verifier.
 *
 * <p>Nothing here prints a token, a code or a verifier, and a failure says what step and what status, never
 * the body: a body can hold an address.
 */
final class Oidc {

    /** The fake server's client id for the apps; auth-service accepts it as an audience. */
    private static final String CLIENT_ID = "kapp-app-dev";
    /** Never reached: the redirect is read, not followed. The test server accepts any. */
    private static final String REDIRECT_URI = "http://127.0.0.1/e2e-callback";

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final SecureRandom RANDOM = new SecureRandom();

    private Oidc() {}

    /** The ID token of the person who types `userName` at the login page. */
    static String idToken(String userName) {
        try {
            HttpClient http = HttpClient.newBuilder()
                    .followRedirects(HttpClient.Redirect.NEVER)
                    .cookieHandler(new CookieManager())
                    .connectTimeout(Duration.ofSeconds(10))
                    .build();
            JsonNode discovery = JSON.readTree(
                    get(http, Stack.OIDC + "/.well-known/openid-configuration", "reading the discovery document"));
            String authorize = discovery.path("authorization_endpoint").asText();
            String token = discovery.path("token_endpoint").asText();

            String verifier = random(48);
            String state = random(16);
            String challenge = Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(MessageDigest.getInstance("SHA-256").digest(verifier.getBytes(StandardCharsets.US_ASCII)));
            Map<String, String> query = new HashMap<>();
            query.put("client_id", CLIENT_ID);
            query.put("response_type", "code");
            query.put("redirect_uri", REDIRECT_URI);
            query.put("scope", "openid profile email");
            query.put("state", state);
            query.put("nonce", random(16));
            query.put("code_challenge", challenge);
            query.put("code_challenge_method", "S256");
            String authorizeUrl = authorize + "?" + form(query);

            // The login page, then its form posted back to the same address with the user name typed in.
            get(http, authorizeUrl, "opening the login page");
            Map<String, String> login = new HashMap<>();
            login.put("username", userName);
            login.put("claims", "");
            HttpResponse<String> redirect = http.send(
                    HttpRequest.newBuilder(URI.create(authorizeUrl))
                            .header("Content-Type", "application/x-www-form-urlencoded")
                            .POST(HttpRequest.BodyPublishers.ofString(form(login)))
                            .build(),
                    HttpResponse.BodyHandlers.ofString());
            if (redirect.statusCode() / 100 != 3) {
                throw new AssertionError("The test sign-in server did not redirect after the login form (status "
                        + redirect.statusCode() + ")");
            }
            String code = param(redirect.headers().firstValue("Location").orElse(""), "code");
            String returned = param(redirect.headers().firstValue("Location").orElse(""), "state");
            if (code == null || !state.equals(returned)) {
                throw new AssertionError("The redirect after the login form carried no code, or not our state");
            }

            Map<String, String> exchange = new HashMap<>();
            exchange.put("grant_type", "authorization_code");
            exchange.put("code", code);
            exchange.put("redirect_uri", REDIRECT_URI);
            exchange.put("client_id", CLIENT_ID);
            exchange.put("code_verifier", verifier);
            HttpResponse<String> tokens = http.send(
                    HttpRequest.newBuilder(URI.create(token))
                            .header("Content-Type", "application/x-www-form-urlencoded")
                            .POST(HttpRequest.BodyPublishers.ofString(form(exchange)))
                            .build(),
                    HttpResponse.BodyHandlers.ofString());
            if (tokens.statusCode() != 200) {
                throw new AssertionError("Swapping the code for the ID token answered " + tokens.statusCode());
            }
            String idToken = JSON.readTree(tokens.body()).path("id_token").asText("");
            if (idToken.isEmpty()) {
                throw new AssertionError("The token endpoint returned no ID token");
            }
            return idToken;
        } catch (AssertionError e) {
            throw e;
        } catch (Exception e) {
            throw new AssertionError("Signing in through the test server failed (" + e.getClass().getSimpleName() + ")", e);
        }
    }

    private static String get(HttpClient http, String url, String doing) throws Exception {
        HttpResponse<String> response = http.send(
                HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(15)).build(),
                HttpResponse.BodyHandlers.ofString());
        if (response.statusCode() != 200) {
            throw new AssertionError("The test sign-in server answered " + response.statusCode() + " while " + doing);
        }
        return response.body();
    }

    private static String form(Map<String, String> values) {
        StringJoiner joined = new StringJoiner("&");
        values.forEach((k, v) -> joined.add(URLEncoder.encode(k, StandardCharsets.UTF_8) + "="
                + URLEncoder.encode(v, StandardCharsets.UTF_8)));
        return joined.toString();
    }

    private static String param(String location, String name) {
        int q = location.indexOf('?');
        if (q < 0) {
            return null;
        }
        for (String pair : location.substring(q + 1).split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0 && pair.substring(0, eq).equals(name)) {
                return URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8);
            }
        }
        return null;
    }

    private static String random(int bytes) {
        byte[] raw = new byte[bytes];
        RANDOM.nextBytes(raw);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw);
    }
}
