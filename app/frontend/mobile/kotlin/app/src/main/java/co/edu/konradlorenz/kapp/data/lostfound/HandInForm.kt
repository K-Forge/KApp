package co.edu.konradlorenz.kapp.data.lostfound

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

/** The form's fields, so a refusal can be shown under the one it is about. The code is last on screen. */
enum class HandInField { Category, Description, Place, FoundAt, Code }

/** What is wrong with one field. [Server] carries the API's own Spanish sentence for a `400` the form did not catch. */
sealed interface HandInIssue {
    data object CategoryMissing : HandInIssue
    data object DescriptionShort : HandInIssue
    data object DescriptionLong : HandInIssue
    data object PlaceMissing : HandInIssue
    data object FoundInTheFuture : HandInIssue
    data object FoundTooLongAgo : HandInIssue
    data object CodeShape : HandInIssue

    /** One refusal for a code that is wrong, expired or already used: it does not say which, and neither do we. */
    data object CodeRejected : HandInIssue

    data class Server(val message: String?) : HandInIssue
}

/**
 * What the person fills in. The code is kept as typed; [normalizedCode] is what is sent. It is a
 * secret for as long as it lives, so no `toString` prints it.
 */
data class HandInForm(
    val code: String = "",
    val categoryCode: String? = null,
    val description: String = "",
    val buildingCode: String? = null,
    val floorCode: String? = null,
    val spaceCode: String? = null,
    val foundAt: Instant,
) {
    val normalizedCode: String get() = code.filterNot { it.isWhitespace() }.uppercase()
    val trimmedDescription: String get() = description.trim()

    /**
     * The contract's own checks, before anything is sent: a code is not spent on a form that would be
     * refused, and a wrong code is not tried against the limited attempts. Lengths are UTF-16 units,
     * which is what `String.length` counts and the service counts.
     */
    fun issues(now: Instant): Map<HandInField, HandInIssue> {
        val found = linkedMapOf<HandInField, HandInIssue>()
        if (categoryCode == null) found[HandInField.Category] = HandInIssue.CategoryMissing
        val length = trimmedDescription.length
        if (length < DESCRIPTION_MIN) found[HandInField.Description] = HandInIssue.DescriptionShort
        else if (length > DESCRIPTION_MAX) found[HandInField.Description] = HandInIssue.DescriptionLong
        if (buildingCode == null || (spaceCode != null && floorCode == null)) found[HandInField.Place] = HandInIssue.PlaceMissing
        // The contract accepts up to 5 minutes ahead for a phone clock that runs fast; the form accepts
        // none, so a date in the future is never sent.
        if (foundAt.isAfter(now)) found[HandInField.FoundAt] = HandInIssue.FoundInTheFuture
        else if (Duration.between(foundAt, now) > LONGEST_AGO) found[HandInField.FoundAt] = HandInIssue.FoundTooLongAgo
        val code = normalizedCode
        if (code.length != CODE_LENGTH || !code.all { it in ALPHABET }) found[HandInField.Code] = HandInIssue.CodeShape
        return found
    }

    /** Whether this is still the object of an earlier send: everything but the code, which may be a new one. */
    fun isSameObjectAs(other: HandInForm) =
        categoryCode == other.categoryCode && trimmedDescription == other.trimmedDescription &&
            buildingCode == other.buildingCode && floorCode == other.floorCode &&
            spaceCode == other.spaceCode && foundAt == other.foundAt

    fun request() = HandInRequest(
        handInCode = normalizedCode,
        categoryCode = categoryCode.orEmpty(),
        description = trimmedDescription,
        place = PlaceRequest(buildingCode.orEmpty(), floorCode, spaceCode),
        foundAt = foundAt.truncatedTo(ChronoUnit.SECONDS).atZone(CAMPUS).format(DateTimeFormatter.ISO_OFFSET_DATE_TIME),
    )

    override fun toString() = "HandInForm(categoryCode=$categoryCode, buildingCode=$buildingCode)"

    companion object {
        const val DESCRIPTION_MIN = 5
        const val DESCRIPTION_MAX = 300
        const val CODE_LENGTH = 8
        val LONGEST_AGO: Duration = Duration.ofDays(30)
        val CAMPUS: ZoneId = ZoneId.of("America/Bogota")

        /** The contract's alphabet: no 0, O, 1, I or L. */
        val ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789".toSet()

        /** The API's field names, as `details[].field` sends them, to the form's. */
        fun fieldNamed(name: String?): HandInField? = when {
            name == null -> null
            name.startsWith("place") -> HandInField.Place
            name == "handInCode" -> HandInField.Code
            name == "categoryCode" -> HandInField.Category
            name == "description" -> HandInField.Description
            name == "foundAt" -> HandInField.FoundAt
            else -> null
        }
    }
}
