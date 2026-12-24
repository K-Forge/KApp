package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.notification.security.Member;
import co.edu.konradlorenz.kapp.notification.service.InboxService;
import co.edu.konradlorenz.kapp.notification.web.dto.MarkAllReadRequest;
import co.edu.konradlorenz.kapp.notification.web.dto.MarkAllReadResult;
import co.edu.konradlorenz.kapp.notification.web.dto.NotificationPageDto;
import co.edu.konradlorenz.kapp.notification.web.dto.UnreadCountDto;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/** The caller's inbox. Nothing here takes a person's id: it is always the token's {@code sub}. */
@RestController
@RequestMapping("/api/notifications/me")
@Member
@Tag(name = "Inbox")
public class InboxController {

    private final InboxService inbox;

    public InboxController(InboxService inbox) {
        this.inbox = inbox;
    }

    @GetMapping
    public NotificationPageDto list(
            @RequestParam(defaultValue = "" + InboxService.DEFAULT_LIMIT) int limit,
            @RequestParam(required = false) String cursor,
            @RequestParam(defaultValue = "false") boolean unreadOnly) {
        return inbox.page(CurrentUser.id(), limit, unreadOnly, cursor);
    }

    @GetMapping("/unread-count")
    public UnreadCountDto unreadCount() {
        return new UnreadCountDto(inbox.unreadCount(CurrentUser.id()));
    }

    @PutMapping("/items/{notificationId}/read")
    public Map<String, Long> markRead(@PathVariable String notificationId) {
        return Map.of("unreadCount", inbox.markRead(CurrentUser.id(), notificationId));
    }

    @PostMapping("/read-all")
    public MarkAllReadResult markAllRead(@RequestBody(required = false) MarkAllReadRequest body) {
        return inbox.markAllRead(CurrentUser.id(), body == null ? null : body.upTo());
    }
}
