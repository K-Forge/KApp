package co.edu.konradlorenz.kapp.lostandfound.domain;

/** Where an object stands. Only {@code IN_STORAGE} is created here; the other moves come with claims and delivery. */
public enum ItemStatus {
    IN_STORAGE,
    RESERVED,
    DELIVERED
}
