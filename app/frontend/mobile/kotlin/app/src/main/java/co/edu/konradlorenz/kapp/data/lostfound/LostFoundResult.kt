package co.edu.konradlorenz.kapp.data.lostfound

/** What a call to lost and found came to: its answer, or exactly one [LostFoundProblem]. */
sealed interface LostFoundResult<out T> {
    data class Ok<T>(val value: T) : LostFoundResult<T>
    data class Failed(val problem: LostFoundProblem) : LostFoundResult<Nothing>
}

/**
 * Why a call failed, said as the screen needs it. The kinds are the ones the contract keeps apart
 * and, as importantly, the ones it keeps together:
 *
 * - [Unavailable] is a `502`, a `504`, or a `503` with no `Retry-After` (the gateway's: nothing is
 *   behind the route). It is never an empty list: the app does not know what is in storage.
 * - [Busy] is the service's own `503`, which always carries `Retry-After`; nothing was spent.
 * - [CodeRejected] is the hand-in's `403`: a wrong code, an expired one and a used one are one
 *   body on purpose, so there is no field that says which.
 * - [Conflict] is a `409`, which joins several causes (an object no longer in storage, two claims
 *   already sent, three open, one's own hand-in, a claim that is not confirmed). It names none.
 */
sealed interface LostFoundProblem {
    /** The request did not reach a server, or its answer never came back. */
    data object Offline : LostFoundProblem

    data object Unavailable : LostFoundProblem

    data class Busy(val retryAfterSeconds: Int) : LostFoundProblem

    /** Too many wrong codes: nothing is accepted, even a right code, for [retryAfterSeconds] (null when unreadable). */
    data class Throttled(val retryAfterSeconds: Int?) : LostFoundProblem

    data object CodeRejected : LostFoundProblem

    /** The account may not use this part of KApp. */
    data object Forbidden : LostFoundProblem

    data object Conflict : LostFoundProblem

    data object NotFound : LostFoundProblem

    /**
     * A `400`: [field] is the one the API names in `details`, when it names one, so the form can
     * show the error there. [message] is the API's own Spanish sentence.
     */
    data class Invalid(val field: String?, val message: String?) : LostFoundProblem

    /** The token was refused and could not be renewed. */
    data object SignedOut : LostFoundProblem

    /** Anything else: a `500`, an answer that cannot be read. */
    data object Failed : LostFoundProblem

    /**
     * Whether, for a **write**, nobody can tell if it was applied: the answer may have been lost
     * on its way back. The screen then reads the lists again before it says anything or offers to
     * repeat. A [Busy], a [Throttled] or a [CodeRejected] is an answer that says it was not.
     */
    val outcomeUnknown: Boolean
        get() = this == Offline || this == Unavailable || this == Failed
}
