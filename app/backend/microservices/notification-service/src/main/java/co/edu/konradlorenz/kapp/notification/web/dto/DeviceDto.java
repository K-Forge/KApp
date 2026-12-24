package co.edu.konradlorenz.kapp.notification.web.dto;

import co.edu.konradlorenz.kapp.notification.domain.StoredDevice;

import java.time.Instant;

/** What the API shows of a device. The token is not in it. */
public record DeviceDto(String id, String platform, Instant registeredAt, Instant lastSeenAt) {

    public static DeviceDto of(StoredDevice d) {
        return new DeviceDto(d.id(), d.platform(), d.registeredAt(), d.lastSeenAt());
    }
}
