package co.edu.konradlorenz.kapp.report.place;

/** The map did not answer, or answered something this service cannot use. The caller may try again; the report was not stored. */
public class MapUnavailableException extends RuntimeException {

    public MapUnavailableException(Throwable cause) {
        super("El mapa no responde en este momento. Vuelve a intentarlo en un momento.", cause);
    }
}
