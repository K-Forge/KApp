package co.edu.konradlorenz.kapp.data.lostfound

import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.POST
import retrofit2.http.Path
import retrofit2.http.Query

/**
 * docs/api/lost-and-found.openapi.yaml (1.0.3), the member's routes. Reception's are the portal's.
 * The gateway routes everything under `/api/lost-and-found`. A refusal comes as an `HttpException`, and
 * [LostFoundRepository] turns it into what a screen can say.
 *
 * There is no route for one object or one claim: a screen shows what the list gave it.
 */
interface LostFoundApi {

    @GET("api/lost-and-found/categories")
    suspend fun categories(): CategoryList

    /**
     * The objects in storage, newest first. [cursor] is the `nextCursor` of the last page, as it
     * came; it is tied to the filters of the request that produced it, so changing a filter
     * starts again without one (`400` otherwise).
     */
    @GET("api/lost-and-found/items")
    suspend fun items(
        @Query("limit") limit: Int? = null,
        @Query("cursor") cursor: String? = null,
        @Query("categoryCode") categoryCode: String? = null,
        @Query("buildingCode") buildingCode: String? = null,
    ): Page<PublicItem>

    @POST("api/lost-and-found/items")
    suspend fun handIn(@Body request: HandInRequest): HandedInItem

    @GET("api/lost-and-found/me/handed-in")
    suspend fun myHandIns(
        @Query("limit") limit: Int? = null,
        @Query("cursor") cursor: String? = null,
    ): Page<HandedInItem>

    @POST("api/lost-and-found/items/{itemId}/claims")
    suspend fun claim(@Path("itemId") itemId: String, @Body request: ClaimRequest): MyClaim

    @GET("api/lost-and-found/me/claims")
    suspend fun myClaims(
        @Query("limit") limit: Int? = null,
        @Query("cursor") cursor: String? = null,
    ): Page<MyClaim>

    @POST("api/lost-and-found/me/claims/{claimId}/cancel")
    suspend fun cancelClaim(@Path("claimId") claimId: String): MyClaim

    /** `201` only for a confirmed claim of the caller; anything else is `409` and no code. */
    @POST("api/lost-and-found/me/claims/{claimId}/delivery-code")
    suspend fun deliveryCode(@Path("claimId") claimId: String): retrofit2.Response<DeliveryCode>
}
