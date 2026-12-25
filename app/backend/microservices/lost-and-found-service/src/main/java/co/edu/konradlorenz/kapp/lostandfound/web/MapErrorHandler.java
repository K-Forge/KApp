package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.lostandfound.place.MapUnavailableException;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.util.List;

/** The map could not answer: 503 with {@code Retry-After}. Nothing was spent. */
@RestControllerAdvice
@Order(Ordered.HIGHEST_PRECEDENCE)
public class MapErrorHandler {

    @ExceptionHandler(MapUnavailableException.class)
    public ResponseEntity<ApiError> unavailable(MapUnavailableException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                .header(HttpHeaders.RETRY_AFTER, "5")
                .body(ApiError.of(503, HttpStatus.SERVICE_UNAVAILABLE.getReasonPhrase(), ex.getMessage(),
                        request.getRequestURI(), List.of()));
    }
}
