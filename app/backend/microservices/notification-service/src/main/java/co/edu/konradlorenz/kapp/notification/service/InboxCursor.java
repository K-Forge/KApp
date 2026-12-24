package co.edu.konradlorenz.kapp.notification.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.time.Instant;
import java.util.Base64;
import java.util.List;

/**
 * Where a page of the inbox ended: the {@code createdAt} (in milliseconds) and the {@code id} of its
 * last notification, and the filter it was issued for. The next page is what comes strictly after
 * that place in the order, so a notice that arrives meanwhile, being newer than the first page,
 * can never fall in the middle of the list.
 *
 * <p>Opaque to the client. Nothing in it is a secret and nothing in it widens what a person can
 * read: the query still filters by the caller.
 */
public record InboxCursor(long t, String i, boolean u) {

    private static final ObjectMapper JSON = new ObjectMapper();

    String encode() {
        try {
            return Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(JSON.writeValueAsBytes(this));
        } catch (Exception e) {
            throw new IllegalStateException("a cursor always serialises", e);
        }
    }

    Instant createdAt() {
        return Instant.ofEpochMilli(t);
    }

    static InboxCursor of(StoredLast last, boolean unreadOnly) {
        return new InboxCursor(last.createdAt().toEpochMilli(), last.id(), unreadOnly);
    }

    /** What a cursor needs from the last notification of a page. */
    record StoredLast(Instant createdAt, String id) {
    }

    /**
     * @throws BusinessRuleException (400) for a cursor that does not decode, was issued for the
     *         other {@code unreadOnly}, or points further back than a notice can still exist
     */
    static InboxCursor decode(String raw, boolean unreadOnly, Instant oldest) {
        InboxCursor cursor;
        try {
            cursor = JSON.readValue(Base64.getUrlDecoder().decode(raw), InboxCursor.class);
        } catch (Exception e) {
            throw invalid("not a cursor this service issued");
        }
        if (cursor.i() == null || cursor.i().isBlank() || cursor.i().length() > 64) {
            throw invalid("not a cursor this service issued");
        }
        if (cursor.u() != unreadOnly) {
            throw invalid("issued for a different unreadOnly");
        }
        if (cursor.createdAt().isBefore(oldest)) {
            throw invalid("too old to be trusted");
        }
        return cursor;
    }

    private static BusinessRuleException invalid(String issue) {
        return new BusinessRuleException(
                "El cursor no es válido. Vuelve a cargar la bandeja desde el principio.",
                List.of(new ApiError.FieldIssue("cursor", issue)));
    }

}
