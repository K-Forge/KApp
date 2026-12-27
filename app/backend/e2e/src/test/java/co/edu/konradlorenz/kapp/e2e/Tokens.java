package co.edu.konradlorenz.kapp.e2e;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Access tokens that must not open anything: each is a real one's claims with one thing wrong. The ones "signed
 * by the right key" use the key this run generated for auth-service, read from the run's own `.env`, so what is
 * being tested is the check of expiry, issuer and audience and not only the check of the signature. Nothing here
 * prints a token or the key.
 */
final class Tokens {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Base64.Encoder B64 = Base64.getUrlEncoder().withoutPadding();

    private Tokens() {}

    /** Every bad token, by what is wrong with it. `template` is a real access token; `admin` says what to claim. */
    static Map<String, String> bad(String template, String microsoftIdToken, String refreshToken) {
        JsonNode header = decode(template.split("\\.")[0]);
        JsonNode claims = decode(template.split("\\.")[1]);
        long now = Instant.now().getEpochSecond();
        PrivateKey real = signingKey();
        PrivateKey other = anotherKey();

        Map<String, String> bad = new LinkedHashMap<>();
        bad.put("not a token", "not-a-token");
        bad.put("signed by another key", sign(header, everything(claims, now + 3600), other));
        bad.put("unsigned (alg none)", unsigned(everything(claims, now + 3600)));
        bad.put("expired, signed by the right key", sign(header, everything(claims, now - 3600), real));
        ObjectNode otherIssuer = everything(claims, now + 3600);
        otherIssuer.put("iss", "https://elsewhere.example");
        bad.put("another issuer, signed by the right key", sign(header, otherIssuer, real));
        ObjectNode otherAudience = everything(claims, now + 3600);
        otherAudience.putArray("aud").add("somewhere-else");
        bad.put("another audience, signed by the right key", sign(header, otherAudience, real));
        bad.put("payload changed after signing", changedAfterSigning(template));
        bad.put("the Microsoft ID token", microsoftIdToken);
        bad.put("a refresh token as access token", refreshToken);
        return bad;
    }

    /** The claims of a token that would open anything if it were believed: every role. */
    private static ObjectNode everything(JsonNode claims, long expires) {
        ObjectNode copy = ((ObjectNode) claims).deepCopy();
        copy.put("exp", expires);
        copy.put("iat", Math.min(copy.path("iat").asLong(expires - 60), expires - 60));
        var roles = copy.putArray("roles");
        for (String role : new String[] {"ROLE_ADMIN", "ROLE_STAFF", "ROLE_RECEPTION", "ROLE_MAINTENANCE", "ROLE_STUDENT",
                "ROLE_PROFESSOR", "ROLE_GUEST", "ROLE_UNASSIGNED"}) {
            roles.add(role);
        }
        return copy;
    }

    private static String sign(JsonNode header, JsonNode claims, PrivateKey key) {
        try {
            String signingInput = B64.encodeToString(JSON.writeValueAsBytes(header)) + "."
                    + B64.encodeToString(JSON.writeValueAsBytes(claims));
            Signature signature = Signature.getInstance("SHA256withRSA");
            signature.initSign(key);
            signature.update(signingInput.getBytes(StandardCharsets.US_ASCII));
            return signingInput + "." + B64.encodeToString(signature.sign());
        } catch (Exception e) {
            throw new AssertionError("Could not forge a token (" + e.getClass().getSimpleName() + ")");
        }
    }

    private static String unsigned(JsonNode claims) {
        try {
            ObjectNode header = JSON.createObjectNode();
            header.put("alg", "none");
            header.put("typ", "JWT");
            return B64.encodeToString(JSON.writeValueAsBytes(header)) + "." + B64.encodeToString(JSON.writeValueAsBytes(claims)) + ".";
        } catch (Exception e) {
            throw new AssertionError("Could not forge a token (" + e.getClass().getSimpleName() + ")");
        }
    }

    /** A real token whose payload now says every role, with the signature it had. */
    private static String changedAfterSigning(String template) {
        String[] parts = template.split("\\.");
        try {
            return parts[0] + "." + B64.encodeToString(JSON.writeValueAsBytes(everything(decode(parts[1]), Instant.now().getEpochSecond() + 3600)))
                    + "." + parts[2];
        } catch (Exception e) {
            throw new AssertionError("Could not forge a token (" + e.getClass().getSimpleName() + ")");
        }
    }

    private static JsonNode decode(String segment) {
        try {
            return JSON.readTree(Base64.getUrlDecoder().decode(segment));
        } catch (Exception e) {
            throw new AssertionError("A token the stack issued could not be read");
        }
    }

    private static PrivateKey anotherKey() {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(2048);
            KeyPair pair = generator.generateKeyPair();
            return pair.getPrivate();
        } catch (Exception e) {
            throw new AssertionError("Could not make a key");
        }
    }

    /** The signing key of this run: from KAPP_E2E_SIGNING_KEY, or the run's `.env`. Says where it looked, never what it found. */
    private static PrivateKey signingKey() {
        String encoded = System.getenv("KAPP_E2E_SIGNING_KEY");
        if (encoded == null || encoded.isBlank()) {
            Path file = Path.of(System.getenv().getOrDefault("KAPP_E2E_ENV", "../microservices/.env"));
            try {
                for (String line : Files.readAllLines(file)) {
                    if (line.startsWith("KAPP_JWT_PRIVATE_KEY=")) {
                        encoded = line.substring(line.indexOf('=') + 1).replace("'", "").trim();
                    }
                }
            } catch (java.io.IOException e) {
                throw new AssertionError("The run's .env could not be read to find its signing key; set KAPP_E2E_ENV or KAPP_E2E_SIGNING_KEY");
            }
        }
        if (encoded == null || encoded.isBlank()) {
            throw new AssertionError("The run's .env holds no KAPP_JWT_PRIVATE_KEY, so tokens signed by the right key cannot be forged");
        }
        try {
            String pem = new String(Base64.getDecoder().decode(encoded), StandardCharsets.US_ASCII)
                    .replaceAll("-----[A-Z ]+-----", "").replaceAll("\\s", "");
            return KeyFactory.getInstance("RSA").generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(pem)));
        } catch (Exception e) {
            throw new AssertionError("The signing key of the run is not in the format the scripts write (" + e.getClass().getSimpleName() + ")");
        }
    }
}
