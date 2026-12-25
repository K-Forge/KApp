package co.edu.konradlorenz.kapp.lostandfound.domain;

/** What happened to an object, as the contract lists it. */
public enum EventType {
    HANDED_IN,
    CLAIM_SUBMITTED,
    CLAIM_CONFIRMED,
    CLAIM_REJECTED,
    CLAIM_CANCELLED,
    CLAIM_RELEASED,
    DELIVERY_CODE_ISSUED,
    DELIVERED
}
