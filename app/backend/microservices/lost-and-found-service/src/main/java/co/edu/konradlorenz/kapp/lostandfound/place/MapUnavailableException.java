package co.edu.konradlorenz.kapp.lostandfound.place;

/** The map did not answer, or answered something this service cannot use. The caller may try again; nothing was spent. */
public class MapUnavailableException extends RuntimeException {

    public MapUnavailableException(Throwable cause) {
        super("El mapa no responde en este momento. Vuelve a intentarlo en un momento.", cause);
    }
}
