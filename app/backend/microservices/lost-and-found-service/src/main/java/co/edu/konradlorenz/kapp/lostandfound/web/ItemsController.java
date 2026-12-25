package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.security.Community;
import co.edu.konradlorenz.kapp.lostandfound.service.HandInService;
import co.edu.konradlorenz.kapp.lostandfound.service.ItemListService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PublicItemDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.http.HttpStatus;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lost-and-found")
@Community
@Validated
public class ItemsController {

    private final HandInService handIn;
    private final ItemListService lists;

    public ItemsController(HandInService handIn, ItemListService lists) {
        this.handIn = handIn;
        this.lists = lists;
    }

    @GetMapping("/items")
    public PageDto<PublicItemDto> list(@RequestParam(required = false) String categoryCode,
                                       @RequestParam(required = false) String buildingCode,
                                       @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                       @RequestParam(required = false) String cursor) {
        return lists.inStorage(categoryCode, buildingCode, limit, cursor);
    }

    @PostMapping("/items")
    @ResponseStatus(HttpStatus.CREATED)
    public HandedInItemDto handIn(@Valid @RequestBody HandInRequest form) {
        return handIn.handIn(form);
    }

    @GetMapping("/me/handed-in")
    public PageDto<HandedInItemDto> mine(@RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                         @RequestParam(required = false) String cursor) {
        return lists.handedInBy(CurrentUser.id(), limit, cursor);
    }
}
