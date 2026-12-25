package co.edu.konradlorenz.kapp.lostandfound.service;

/** Concurrent requests kept colliding on one document and none could finish; the caller may try again. */
public class BusyException extends RuntimeException {

    public BusyException(Throwable cause) {
        super("Estamos atendiendo muchas solicitudes. Vuelve a intentarlo en un momento.", cause);
    }
}
