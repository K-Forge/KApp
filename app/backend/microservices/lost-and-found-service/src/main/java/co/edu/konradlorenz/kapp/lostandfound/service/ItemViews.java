package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.Category;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.MyClaimDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PlaceDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PublicItemDto;

/** The views of an object a member may see. None of them has the description, the e-mail or who handed it in but the person. */
final class ItemViews {

    private ItemViews() {
    }

    static PublicItemDto publicItem(StoredItem item) {
        return new PublicItemDto(item.id(), item.categoryCode(), categoryName(item), place(item), item.foundOn());
    }

    static MyClaimDto myClaim(StoredClaim claim, StoredItem item) {
        return new MyClaimDto(claim.id(), claim.status().name(), publicItem(item), claim.createdAt(), claim.updatedAt());
    }

    static HandedInItemDto handedIn(StoredItem item) {
        return new HandedInItemDto(item.id(), item.status().name(), item.categoryCode(), categoryName(item),
                place(item), item.foundOn(), item.handedInAt());
    }

    private static PlaceDto place(StoredItem item) {
        return new PlaceDto(item.buildingCode(), item.buildingName(), item.floorCode(), item.floorName(), item.spaceCode(), item.spaceName());
    }

    private static String categoryName(StoredItem item) {
        return Category.byCode(item.categoryCode()).map(Category::displayName).orElse(item.categoryCode());
    }
}
