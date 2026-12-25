package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.common.error.ConflictException;
import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;

/**
 * The two answers a claim can get that say nothing about why. One message for every 409, so a person who handed the
 * object in, one over a limit and one who is late cannot tell which rule refused them; and one 404 for an id that does
 * not exist and one that is not theirs.
 */
final class NotFoundOrNotAllowed {

    private NotFoundOrNotAllowed() {
    }

    static ResourceNotFoundException notFound() {
        return new ResourceNotFoundException("No encontramos lo que buscas.");
    }

    static ConflictException conflict() {
        return new ConflictException("Esta acción no es posible en el estado actual.");
    }
}
