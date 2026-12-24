package co.edu.konradlorenz.kapp.notification.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code toString} is hidden on purpose: the token is a secret of the phone and must not reach a log. */
public record DeviceRegistrationRequest(
        @NotNull Platform platform,
        @NotBlank @Size(min = 20, max = 4096) String token) {

    public enum Platform { ANDROID, IOS }

    @Override
    public String toString() {
        return "DeviceRegistrationRequest[platform=" + platform + ", token=***]";
    }
}
