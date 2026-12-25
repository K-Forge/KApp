package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.security.Community;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.service.ClaimListService;
import co.edu.konradlorenz.kapp.lostandfound.service.ClaimService;
import co.edu.konradlorenz.kapp.lostandfound.service.DeliveryService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ClaimRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInCodeDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.MyClaimDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.PageDto;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.http.HttpStatus;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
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
public class ClaimsController {

    private final ClaimService claims;
    private final ClaimListService lists;
    private final DeliveryService delivery;

    public ClaimsController(ClaimService claims, ClaimListService lists, DeliveryService delivery) {
        this.delivery = delivery;
        this.claims = claims;
        this.lists = lists;
    }

    @PostMapping("/items/{itemId}/claims")
    @ResponseStatus(HttpStatus.CREATED)
    public MyClaimDto claim(@PathVariable String itemId, @Valid @RequestBody ClaimRequest request) {
        return claims.submit(itemId, request);
    }

    @GetMapping("/me/claims")
    public PageDto<MyClaimDto> mine(@RequestParam(defaultValue = "20") @Min(1) @Max(50) int limit,
                                    @RequestParam(required = false) String cursor) {
        return lists.mine(CurrentUser.id(), limit, cursor);
    }

    @PostMapping("/me/claims/{claimId}/cancel")
    public MyClaimDto cancel(@PathVariable String claimId) {
        return claims.cancel(claimId);
    }

    /** The code is in this answer and nowhere else: not in a log, not in the database. */
    @PostMapping("/me/claims/{claimId}/delivery-code")
    @ResponseStatus(HttpStatus.CREATED)
    public HandInCodeDto deliveryCode(@PathVariable String claimId) {
        return DeliveryService.asBody(delivery.issueCode(claimId));
    }
}
