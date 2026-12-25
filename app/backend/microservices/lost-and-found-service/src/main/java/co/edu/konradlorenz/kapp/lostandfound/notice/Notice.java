package co.edu.konradlorenz.kapp.lostandfound.notice;

/** What a person is told: a type notification-service knows, two short texts and where a tap leads. */
public record Notice(String type, String title, String body, String targetKind, String targetId) {
}
