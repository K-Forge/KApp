package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.domain.Category;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PlaceDto;

/** The views of an object a member may see. None has the description, the e-mail or who handed it in but the person. */
final class ItemViews {

    private ItemViews() {
    }

    static HandedInItemDto handedIn(StoredItem item) {
        return new HandedInItemDto(item.id(), item.status().name(), item.categoryCode(), categoryName(item),
                place(item), item.foundOn(), item.handedInAt());
    }

    private static PlaceDto place(StoredItem item) {
        return new PlaceDto(item.buildingCode(), null, item.floorCode(), null, item.spaceCode(), null);
    }

    private static String categoryName(StoredItem item) {
        return Category.byCode(item.categoryCode()).map(Category::displayName).orElse(item.categoryCode());
    }
}
