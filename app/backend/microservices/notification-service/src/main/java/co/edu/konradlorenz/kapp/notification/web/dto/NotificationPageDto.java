package co.edu.konradlorenz.kapp.notification.web.dto;

import java.util.List;

public record NotificationPageDto(List<NotificationDto> items, String nextCursor, long unreadCount) {
}
