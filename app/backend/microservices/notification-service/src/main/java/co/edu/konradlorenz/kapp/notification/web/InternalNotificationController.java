package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.push.PushDelivery;
import co.edu.konradlorenz.kapp.notification.service.NotificationIntake;
import co.edu.konradlorenz.kapp.notification.web.dto.InternalNotificationRequest;
import co.edu.konradlorenz.kapp.notification.web.dto.NotificationDto;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Service to service. Authenticated by {@code X-Internal-Token} in its own security chain (see
 * {@code InternalApiSecurityConfig}), which answers 401 to everyone while no token is configured.
 * The gateway has no route for {@code /internal/**}.
 */
@RestController
@RequestMapping("/internal/notifications")
@Tag(name = "Internal")
public class InternalNotificationController {

    private final NotificationIntake intake;

    private final PushDelivery push;

    public InternalNotificationController(NotificationIntake intake, PushDelivery push) {
        this.intake = intake;
        this.push = push;
    }

    @PostMapping
    public ResponseEntity<NotificationDto> create(@Valid @RequestBody InternalNotificationRequest request) {
        NotificationIntake.Result result = intake.leave(request);
        if (result.created()) {
            push.deliver(result.notification()); // a retry that finds the notice does not push again
        }
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK)
                .body(NotificationDto.of(result.notification()));
    }
}
