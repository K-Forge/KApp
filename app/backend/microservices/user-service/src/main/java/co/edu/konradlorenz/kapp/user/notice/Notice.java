package co.edu.konradlorenz.kapp.user.notice;

/**
 * What user-service tells a person: a type, a short title and text in Spanish, and where it leads.
 * The text is also the push, so it holds nothing academic and nothing sensitive.
 */
public record Notice(String type, String title, String body, String targetKind, String targetId) {
}
