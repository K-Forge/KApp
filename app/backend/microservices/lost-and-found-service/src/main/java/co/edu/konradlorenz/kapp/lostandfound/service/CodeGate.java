package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.config.CodeProperties;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredCode;
import org.springframework.stereotype.Service;

import java.util.function.Function;

/**
 * The one way in for a code: counts the attempt, then, in one transaction, spends the code and does the work that
 * the code authorises, so the code is not lost if that work fails. A caller validates its request <em>before</em>
 * calling: a request that is malformed answers 400 and never gets here, so it does not spend the code or count.
 *
 * <p>The work may run more than once (see {@link TransactionRunner}). Wrong, expired and used all end as {@link InvalidCodeException}; the attempt then stays counted. A right code
 * gives its attempt back.
 */
@Service
public class CodeGate {

    private final CodeService codes;
    private final AttemptLimiter limiter;
    private final CodeProperties properties;
    private final TransactionRunner transactions;

    public CodeGate(CodeService codes, AttemptLimiter limiter, CodeProperties properties,
                    TransactionRunner transactions) {
        this.codes = codes;
        this.limiter = limiter;
        this.properties = properties;
        this.transactions = transactions;
    }

    public <T> T redeem(CodeKind kind, String code, String account, Function<StoredCode, T> work) {
        String key = kind.name() + ":" + account;
        if (kind == CodeKind.HAND_IN) {
            limiter.reserve(key, properties.handInAttempts(), properties.handInWindow());
        } else {
            limiter.reserve(key, properties.deliveryAttempts(), properties.deliveryWindow());
        }
        T result;
        try {
            result = transactions.run(() -> {
                StoredCode spent = codes.spend(kind, code, account).orElseThrow(InvalidCodeException::new);
                return work.apply(spent);
            });
        } catch (InvalidCodeException wrong) {
            // Only a code that is not valid stays counted.
            throw wrong;
        } catch (RuntimeException failed) {
            // The code was right and the work failed, or the service was busy: it is not a guess.
            limiter.refund(key);
            throw failed;
        }
        limiter.refund(key);
        return result;
    }
}
