package co.edu.konradlorenz.kapp.lostandfound.domain;

import java.util.Arrays;
import java.util.List;
import java.util.Optional;

/**
 * What kind of object it is. A constant list, as the contract says: small, near-static and the
 * same for everybody. Documents, identity cards and bank cards never take a photo, since the
 * photo would show what a claim has to describe.
 */
public enum Category {
    DOCUMENT("Documento", false),
    ID_CARD("Carné o cédula", false),
    BANK_CARD("Tarjeta bancaria", false),
    KEYS("Llaves", true),
    ELECTRONICS("Electrónico", true),
    BAG("Maleta o bolso", true),
    CLOTHING("Ropa", true),
    BOTTLE("Termo o botella", true),
    STATIONERY("Libro o papelería", true),
    ACCESSORY("Accesorio o joya", true),
    OTHER("Otro", true);

    private final String displayName;
    private final boolean photoAllowed;

    Category(String displayName, boolean photoAllowed) {
        this.displayName = displayName;
        this.photoAllowed = photoAllowed;
    }

    public String displayName() {
        return displayName;
    }

    public boolean photoAllowed() {
        return photoAllowed;
    }

    public static List<Category> all() {
        return List.of(values());
    }

    public static Optional<Category> byCode(String code) {
        return Arrays.stream(values()).filter(c -> c.name().equals(code)).findFirst();
    }
}
