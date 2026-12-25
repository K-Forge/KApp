package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.security.Community;
import co.edu.konradlorenz.kapp.lostandfound.service.HandInService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandInRequest;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.HandedInItemDto;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lost-and-found")
@Community
public class ItemsController {

    private final HandInService handIn;

    public ItemsController(HandInService handIn) {
        this.handIn = handIn;
    }

    @PostMapping("/items")
    @ResponseStatus(HttpStatus.CREATED)
    public HandedInItemDto handIn(@Valid @RequestBody HandInRequest form) {
        return handIn.handIn(form);
    }
}
