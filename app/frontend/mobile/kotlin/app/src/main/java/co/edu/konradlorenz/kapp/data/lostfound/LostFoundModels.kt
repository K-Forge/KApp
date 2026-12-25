package co.edu.konradlorenz.kapp.data.lostfound

import kotlinx.serialization.Serializable

/**
 * docs/api/lost-and-found.openapi.yaml (1.0.3), as far as the app reads it. Only what a member
 * sees: Reception's schemas are the portal's. Nothing here has a description of somebody else's
 * object, a reason, an e-mail or an account, because the API never sends one to a member.
 *
 * Statuses stay as the text the API sent and are read through [ItemState] and [ClaimState]: new
 * values are added to the contract without a new version, and one this build does not know must
 * not stop a list from drawing.
 */
@Serializable
data class Category(val code: String, val name: String, val photoAllowed: Boolean)

@Serializable
data class CategoryList(val items: List<Category>)

/** A place as the map's own codes, with their names for the screen. Only the building is certain. */
@Serializable
data class Place(
    val buildingCode: String,
    val buildingName: String,
    val floorCode: String? = null,
    val floorName: String? = null,
    val spaceCode: String? = null,
    val spaceName: String? = null,
)

/** An object as the list shows it: what it is, where and the day, and nothing else. */
@Serializable
data class PublicItem(
    val id: String,
    val categoryCode: String,
    val categoryName: String,
    val place: Place,
    /** `YYYY-MM-DD`, in the campus's time zone. */
    val foundOn: String,
)

/** An object the caller handed in, with where it stands. */
@Serializable
data class HandedInItem(
    val id: String,
    val status: String,
    val categoryCode: String,
    val categoryName: String,
    val place: Place,
    val foundOn: String,
    val handedInAt: String,
) {
    val state: ItemState get() = ItemState.of(status)
}

/** A claim as its owner sees it. A rejected one carries no reason: there is no field for it. */
@Serializable
data class MyClaim(
    val id: String,
    val status: String,
    val item: PublicItem,
    val createdAt: String,
    val updatedAt: String,
) {
    val state: ClaimState get() = ClaimState.of(status)
}

/** One page of a list, newest first. [nextCursor] is opaque: it goes back exactly as it came. */
@Serializable
data class Page<T>(val items: List<T>, val nextCursor: String? = null)

/**
 * The one-time code to show at the desk. It is in the answer that creates it and nowhere else, so
 * this class has no `toString` that prints it: a log line or a saved state must not carry it.
 */
@Serializable
class DeliveryCode(val code: String, val expiresAt: String) {
    override fun toString() = "DeliveryCode(expiresAt=$expiresAt)"
}

@Serializable
data class HandInRequest(
    val handInCode: String,
    val categoryCode: String,
    val description: String,
    val place: PlaceRequest,
    /** With the offset, as the phone knows it: `2026-12-22T14:35:00-05:00`. */
    val foundAt: String,
) {
    /** The code is a secret for as long as it lives: never in a log. */
    override fun toString() = "HandInRequest(categoryCode=$categoryCode, place=$place)"
}

@Serializable
data class PlaceRequest(
    val buildingCode: String,
    val floorCode: String? = null,
    val spaceCode: String? = null,
)

@Serializable
data class ClaimRequest(val description: String) {
    /** What the owner wrote is for Reception alone; it does not go to a log. */
    override fun toString() = "ClaimRequest"
}

/** Where an object stands. [Unknown] is a value added after this build. */
enum class ItemState {
    InStorage, Reserved, Delivered, Unknown;

    companion object {
        fun of(status: String) = when (status) {
            "IN_STORAGE" -> InStorage
            "RESERVED" -> Reserved
            "DELIVERED" -> Delivered
            else -> Unknown
        }
    }
}

/** Where a claim stands. [Completed] is the object collected. */
enum class ClaimState {
    Pending, Confirmed, Rejected, Cancelled, Completed, Unknown;

    /** Whether the claim still counts: the contract allows three of these at once. */
    val open: Boolean get() = this == Pending || this == Confirmed

    companion object {
        fun of(status: String) = when (status) {
            "PENDING" -> Pending
            "CONFIRMED" -> Confirmed
            "REJECTED" -> Rejected
            "CANCELLED" -> Cancelled
            "COMPLETED" -> Completed
            else -> Unknown
        }
    }
}
