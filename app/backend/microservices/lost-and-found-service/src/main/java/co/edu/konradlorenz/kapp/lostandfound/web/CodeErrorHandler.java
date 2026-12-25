package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.lostandfound.service.BusyException;
import co.edu.konradlorenz.kapp.lostandfound.service.InvalidCodeException;
import co.edu.konradlorenz.kapp.lostandfound.service.TooManyAttemptsException;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.util.List;

/**
 * The answers about codes: wrong, too many, and too busy. First in line, because the shared handler's catch-all would otherwise
 * answer 500 for exceptions it does not know. Nothing here ever names the code or the account.
 */
@RestControllerAdvice
@Order(Ordered.HIGHEST_PRECEDENCE)
public class CodeErrorHandler {

    @ExceptionHandler(InvalidCodeException.class)
    public ResponseEntity<ApiError> invalidCode(InvalidCodeException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiError.of(
                403, HttpStatus.FORBIDDEN.getReasonPhrase(), ex.getMessage(), request.getRequestURI(), List.of()));
    }

    @ExceptionHandler(TooManyAttemptsException.class)
    public ResponseEntity<ApiError> tooMany(TooManyAttemptsException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
                .header(HttpHeaders.RETRY_AFTER, Long.toString(ex.retryAfterSeconds()))
                .body(ApiError.of(429, HttpStatus.TOO_MANY_REQUESTS.getReasonPhrase(), ex.getMessage(),
                        request.getRequestURI(), List.of()));
    }

    @ExceptionHandler(BusyException.class)
    public ResponseEntity<ApiError> busy(BusyException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                .header(HttpHeaders.RETRY_AFTER, "1")
                .body(ApiError.of(503, HttpStatus.SERVICE_UNAVAILABLE.getReasonPhrase(), ex.getMessage(),
                        request.getRequestURI(), List.of()));
    }
}
