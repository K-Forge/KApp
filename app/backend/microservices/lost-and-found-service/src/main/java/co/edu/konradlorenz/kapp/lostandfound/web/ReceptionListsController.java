package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.domain.ClaimStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.security.Reception;
import co.edu.konradlorenz.kapp.lostandfound.service.ItemHistoryService;
import co.edu.konradlorenz.kapp.lostandfound.service.ReceptionListService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ItemHistoryDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionClaimDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionItemDto;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** What Reception reads: the objects and the claims, with descriptions and e-mails, and an object's history. */
@RestController
@RequestMapping("/api/lost-and-found/reception")
@Reception
@Validated
public class ReceptionListsController {

    private final ReceptionListService lists;
    private final ItemHistoryService history;

    public ReceptionListsController(ReceptionListService lists, ItemHistoryService history) {
        this.lists = lists;
        this.history = history;
    }

    @GetMapping("/items")
    public PageDto<ReceptionItemDto> items(@RequestParam(required = false) ItemStatus status,
                                           @RequestParam(required = false) @Size(max = 30) String categoryCode,
                                           @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                           @RequestParam(required = false) String cursor) {
        return lists.items(status, categoryCode, limit, cursor);
    }

    @GetMapping("/claims")
    public PageDto<ReceptionClaimDto> claims(@RequestParam(required = false) ClaimStatus status,
                                             @RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                             @RequestParam(required = false) String cursor) {
        return lists.claims(status, limit, cursor);
    }

    /** Everything that happened to the object, oldest first. */
    @GetMapping("/items/{itemId}/history")
    public ItemHistoryDto history(@PathVariable String itemId) {
        return history.of(itemId);
    }
}
