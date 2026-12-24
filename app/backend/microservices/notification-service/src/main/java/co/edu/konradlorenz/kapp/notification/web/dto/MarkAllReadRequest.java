package co.edu.konradlorenz.kapp.notification.web.dto;

import java.time.Instant;

public record MarkAllReadRequest(Instant upTo) {
}
