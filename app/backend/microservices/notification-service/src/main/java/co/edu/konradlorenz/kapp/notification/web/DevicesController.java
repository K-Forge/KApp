package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.notification.security.Member;
import co.edu.konradlorenz.kapp.notification.service.DeviceService;
import co.edu.konradlorenz.kapp.notification.web.dto.DeviceDto;
import co.edu.konradlorenz.kapp.notification.web.dto.DeviceRegistrationRequest;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/notifications/me/devices")
@Member
@Tag(name = "Devices")
public class DevicesController {

    private final DeviceService devices;

    public DevicesController(DeviceService devices) {
        this.devices = devices;
    }

    @PostMapping
    public ResponseEntity<DeviceDto> register(@Valid @RequestBody DeviceRegistrationRequest body) {
        DeviceService.Result result = devices.register(CurrentUser.id(), body);
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK)
                .body(DeviceDto.of(result.device()));
    }

    @DeleteMapping("/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void remove(@PathVariable String deviceId) {
        devices.remove(CurrentUser.id(), deviceId);
    }
}
