package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.config.CodeSecretGuard.CodeSecret;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import org.springframework.stereotype.Component;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.HexFormat;
import java.util.Locale;

/** HMAC-SHA256 of a code under the server's secret, bound to its kind. The only form a code is ever stored in. */
@Component
public class CodeHasher {

    private final SecretKeySpec key;

    public CodeHasher(CodeSecret secret) {
        this.key = new SecretKeySpec(secret.value().getBytes(StandardCharsets.UTF_8), "HmacSHA256");
    }

    public String hash(CodeKind kind, String code) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(key);
            byte[] out = mac.doFinal((kind.name() + ":" + normalize(code)).getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(out);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("HmacSHA256 is not available", e);
        }
    }

    /** A person types it: spaces around it and lower case do not make it a different code. */
    static String normalize(String code) {
        return code == null ? "" : code.strip().toUpperCase(Locale.ROOT);
    }
}
