package co.edu.konradlorenz.kapp.lostandfound.notice;

/**
 * Every text a person can be sent, in one place and in «tú». They show on a locked phone, so none says what the
 * object is, what the person wrote, why Reception decided what it did, who handed the object in or who decided:
 * only what happened. A test reads them all for what must never be in them.
 */
public final class Notices {

    private Notices() {
    }

    public static Notice claimConfirmed(String claimId) {
        return new Notice("CLAIM_CONFIRMED", "Tu reclamo fue confirmado",
                "Genera tu código de entrega en la aplicación y muéstralo en Recepción.", "CLAIM", claimId);
    }

    public static Notice claimRejected(String claimId) {
        return new Notice("CLAIM_REJECTED", "Tu reclamo no fue aceptado",
                "Abre la aplicación para ver el estado de tu reclamo.", "CLAIM", claimId);
    }

    /** Somebody else ended it (a release, or the object went to another person); never for the owner's own withdrawal. */
    public static Notice claimCancelled(String claimId) {
        return new Notice("CLAIM_CANCELLED", "Tu reclamo fue cancelado",
                "Abre la aplicación para ver el estado de tu reclamo.", "CLAIM", claimId);
    }

    public static Notice handedInDelivered(String itemId) {
        return new Notice("HANDED_IN_DELIVERED", "El objeto que entregaste llegó a su dueño",
                "Gracias por entregarlo en Recepción.", "HANDED_IN_ITEM", itemId);
    }
}
