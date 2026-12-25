package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.Base64;
import java.util.List;

/**
 * Where a page ended: the instant (milliseconds) and id of its last entry, and a fingerprint of the filters it was
 * issued for. The next page is what comes strictly after that place in the order, so an object that arrives
 * meanwhile, being newer, cannot fall in the middle of the list. Opaque to the client; nothing in it widens what
 * a person may read, because the query still filters by the caller.
 */
public record PageCursor(long t, String i, String f) {

    private static final ObjectMapper JSON = new ObjectMapper();

    public String encode() {
        try {
            return Base64.getUrlEncoder().withoutPadding().encodeToString(JSON.writeValueAsBytes(this));
        } catch (Exception e) {
            throw new IllegalStateException("a cursor always serialises", e);
        }
    }

    /**
     * A fixed-size fingerprint of the filters (16 characters, base64url of the start of a SHA-256). It is not a
     * secret: it only tells one set of filters from another, and keeps the cursor the same size however long the
     * filters are, so it can never outgrow the 200 characters the contract allows.
     */
    public static String fingerprint(String filters) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(filters.getBytes(StandardCharsets.UTF_8));
            return Base64.getUrlEncoder().withoutPadding().encodeToString(hash).substring(0, 16);
        } catch (java.security.NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 is always there", e);
        }
    }

    public Instant instant() {
        return Instant.ofEpochMilli(t);
    }

    public static PageCursor of(Instant at, String id, String filters) {
        return new PageCursor(at.toEpochMilli(), id, filters);
    }

    /** @throws BusinessRuleException (400) for a cursor that does not decode or was issued for other filters */
    public static PageCursor decode(String raw, String filters) {
        PageCursor cursor;
        try {
            cursor = JSON.readValue(Base64.getUrlDecoder().decode(raw), PageCursor.class);
        } catch (Exception e) {
            throw invalid();
        }
        if (cursor.i() == null || cursor.i().isBlank() || cursor.i().length() > 64 || !filters.equals(cursor.f())) {
            throw invalid();
        }
        return cursor;
    }

    private static BusinessRuleException invalid() {
        return new BusinessRuleException("El cursor no es válido. Vuelve a cargar la lista desde el principio.",
                List.of(new ApiError.FieldIssue("cursor", "not a cursor this service issued for this request")));
    }
}
