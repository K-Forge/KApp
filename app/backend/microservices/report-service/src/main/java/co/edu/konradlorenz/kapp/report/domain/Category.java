package co.edu.konradlorenz.kapp.report.domain;

import java.util.Arrays;
import java.util.List;
import java.util.Optional;

/**
 * What kind of damage it is. A constant list, as the contract says: small, near-static and the
 * same for everybody. New values are added without a new version.
 */
public enum Category {
    LIGHTING("Iluminación"),
    ELECTRICAL("Electricidad o tomas"),
    PLUMBING("Agua o baños"),
    FURNITURE("Mobiliario"),
    DOORS_WINDOWS("Puertas o ventanas"),
    ELEVATOR("Ascensor"),
    CLIMATE("Aire o ventilación"),
    EQUIPMENT("Proyector o equipo"),
    CLEANING("Aseo"),
    OTHER("Otro");

    private final String displayName;

    Category(String displayName) {
        this.displayName = displayName;
    }

    public String displayName() {
        return displayName;
    }

    public static List<Category> all() {
        return List.of(values());
    }

    public static Optional<Category> byCode(String code) {
        return Arrays.stream(values()).filter(c -> c.name().equals(code)).findFirst();
    }
}
