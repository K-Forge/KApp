package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.security.Reception;
import co.edu.konradlorenz.kapp.lostandfound.service.ReceptionDecisionService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReasonRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.ReceptionClaimDto;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** What Reception decides about a claim. */
@RestController
@RequestMapping("/api/lost-and-found/reception/claims/{claimId}")
@Reception
public class ReceptionDecisionsController {

    private final ReceptionDecisionService decisions;

    public ReceptionDecisionsController(ReceptionDecisionService decisions) {
        this.decisions = decisions;
    }

    @PostMapping("/confirm")
    public ReceptionClaimDto confirm(@PathVariable String claimId) {
        return decisions.confirm(claimId);
    }

    @PostMapping("/reject")
    public ReceptionClaimDto reject(@PathVariable String claimId, @Valid @RequestBody ReasonRequest form) {
        return decisions.reject(claimId, form.reason());
    }

    @PostMapping("/release")
    public ReceptionClaimDto release(@PathVariable String claimId, @Valid @RequestBody ReasonRequest form) {
        return decisions.release(claimId, form.reason());
    }
}
