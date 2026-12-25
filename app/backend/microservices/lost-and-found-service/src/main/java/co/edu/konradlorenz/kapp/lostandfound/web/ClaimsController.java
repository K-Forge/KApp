package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.security.Community;
import co.edu.konradlorenz.kapp.lostandfound.service.ClaimService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ClaimRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.MyClaimDto;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lost-and-found")
@Community
public class ClaimsController {

    private final ClaimService claims;

    public ClaimsController(ClaimService claims) {
        this.claims = claims;
    }

    @PostMapping("/items/{itemId}/claims")
    @ResponseStatus(HttpStatus.CREATED)
    public MyClaimDto claim(@PathVariable String itemId, @Valid @RequestBody ClaimRequest request) {
        return claims.submit(itemId, request);
    }
}
