package co.edu.konradlorenz.kapp.data.lostfound

/** What reading again says about a send whose answer never came. */
enum class Arrival {
    /** What was sent is there. */
    Arrived,

    /** The read worked and it is not there. Only now may the screen offer to try again. */
    NotSeen,

    /** The screen could not tell: nothing may be said, and nothing may be offered to repeat. */
    Unknown,
}

/**
 * Whether a hand-in whose answer was lost was applied. The only proof is an id that was not there
 * before the send: an object that looks the same, from another day or the same, is not proof.
 *
 * [before] is the ids of the caller's hand-ins read before the `POST`, or `null` when they could
 * not be read; then nothing can be affirmed. [after] is the first page read now, or `null` when
 * this read failed too. The list is newest first, so a new hand-in is on its first page.
 */
fun handInArrival(before: Set<String>?, after: List<HandedInItem>?): Arrival = when {
    before == null || after == null -> Arrival.Unknown
    after.any { it.id !in before } -> Arrival.Arrived
    else -> Arrival.NotSeen
}

/**
 * Whether a claim whose answer was lost was applied: the caller has, on [itemId], a claim whose id
 * was not in [before]. The same rules as [handInArrival].
 *
 * The state does not matter: a new id on that object proves the claim arrived even if Reception
 * has already rejected it since. Asking for it to be open would say "we do not see it" and offer
 * to send it again.
 */
fun claimArrival(itemId: String, before: Set<String>?, after: List<MyClaim>?): Arrival = when {
    before == null || after == null -> Arrival.Unknown
    after.any { it.item.id == itemId && it.id !in before } -> Arrival.Arrived
    else -> Arrival.NotSeen
}
