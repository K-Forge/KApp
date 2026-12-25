package co.edu.konradlorenz.kapp.lostandfound.domain;

import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

/**
 * A one-time code, as stored: only the keyed hash of it, never the code. {@code subject} is what the
 * code is about (the claim, for a delivery code) and {@code usedAt} is set by the one request that
 * spends it. A TTL index removes the document at {@code expiresAt}.
 */
@Document("codes")
public record StoredCode(
        @Id String id,
        CodeKind kind,
        String hash,
        String subject,
        String issuedBy,
        Instant issuedAt,
        Instant expiresAt,
        Instant usedAt,
        String usedBy) {
}
