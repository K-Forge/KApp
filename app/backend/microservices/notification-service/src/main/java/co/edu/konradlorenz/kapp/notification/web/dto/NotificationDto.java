package co.edu.konradlorenz.kapp.notification.web.dto;

import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;

import java.time.Instant;

public record NotificationDto(
        String id,
        String type,
        String topic,
        String title,
        String body,
        TargetDto target,
        boolean read,
        Instant readAt,
        Instant createdAt,
        Instant expiresAt) {

    public static NotificationDto of(StoredNotification n) {
        return new NotificationDto(n.id(), n.type(), n.topic(), n.title(), n.body(),
                new TargetDto(n.targetKind(), n.targetId()), n.read(), n.readAt(),
                n.createdAt(), n.expiresAt());
    }
}
