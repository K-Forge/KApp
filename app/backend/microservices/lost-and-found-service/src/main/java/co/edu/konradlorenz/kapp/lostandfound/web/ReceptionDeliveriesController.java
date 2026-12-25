package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.security.Reception;
import co.edu.konradlorenz.kapp.lostandfound.service.DeliveryService;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.DeliveryDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.DeliveryRequest;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Closes a delivery with the code the owner shows. */
@RestController
@RequestMapping("/api/lost-and-found/reception")
@Reception
public class ReceptionDeliveriesController {

    private final DeliveryService delivery;

    public ReceptionDeliveriesController(DeliveryService delivery) {
        this.delivery = delivery;
    }

    @PostMapping("/deliveries")
    public DeliveryDto deliver(@Valid @RequestBody DeliveryRequest form) {
        return delivery.deliver(form.code());
    }
}
