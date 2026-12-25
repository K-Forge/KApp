package co.edu.konradlorenz.kapp.data.lostfound

import java.time.Duration
import java.time.Instant

/** A delivery code as the answer carried it. It prints no code: a log line must not carry it. */
class IssuedCode(val code: String, val expiresAt: Instant?, val serverTime: Instant?) {
    override fun toString() = "IssuedCode(expiresAt=$expiresAt)"
}

/**
 * How long a delivery code lasts, decided from the answer and never from the phone's clock. A phone
 * that is an hour ahead would show a fresh code as expired, and one that is behind would show a
 * dead code as alive.
 */
object DeliveryWindow {
    /** The contract: a delivery code is valid for 10 minutes. */
    val VALID: Duration = Duration.ofMinutes(10)

    /**
     * What is left of the code at the moment its answer arrived: the server's `expiresAt` minus the
     * server's `Date` of that same answer, so both are on one clock. With either missing (a proxy
     * that drops `Date`, an unreadable date) it is the contract's 10 minutes, which the server
     * counts from issuing. It is never negative and never more than 10 minutes.
     */
    fun leftOnArrival(expiresAt: Instant?, serverTime: Instant?): Duration {
        if (expiresAt == null || serverTime == null) return VALID
        val left = Duration.between(serverTime, expiresAt)
        return left.coerceIn(Duration.ZERO, VALID)
    }

    private fun Duration.coerceIn(min: Duration, max: Duration) = when {
        this < min -> min
        this > max -> max
        else -> this
    }
}
