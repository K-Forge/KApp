package co.edu.konradlorenz.kapp.report.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Maintenance's routes: {@code ROLE_MAINTENANCE} alone. {@code ROLE_ADMIN} administers accounts and does not read or
 * move other people's reports, so it is refused here too.
 */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasRole('MAINTENANCE')")
public @interface Maintenance {
}
