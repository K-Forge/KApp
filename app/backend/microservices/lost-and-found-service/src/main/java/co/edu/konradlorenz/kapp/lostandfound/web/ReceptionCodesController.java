package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.security.Reception;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInCodeDto;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lost-and-found/reception")
@Reception
public class ReceptionCodesController {

    private final CodeService codes;

    public ReceptionCodesController(CodeService codes) {
        this.codes = codes;
    }

    /** The code is in this response and nowhere else: not in a log, not in the database. */
    @PostMapping("/handin-codes")
    @ResponseStatus(HttpStatus.CREATED)
    public HandInCodeDto issueHandInCode() {
        CodeService.IssuedCode issued = codes.issue(CodeKind.HAND_IN, null, CurrentUser.id());
        return new HandInCodeDto(issued.code(), issued.expiresAt());
    }
}
