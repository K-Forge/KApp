package co.edu.konradlorenz.kapp.notification.push;

/**
 * What a push carries: the text of the notification and where it leads. It holds no token and no
 * user id, so a sender that logs a message by mistake leaks nothing about the phone.
 */
public record PushMessage(String notificationId, String title, String body, String targetKind,
                          String targetId) {
}
