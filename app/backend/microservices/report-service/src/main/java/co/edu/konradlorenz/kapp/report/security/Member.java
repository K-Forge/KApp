package co.edu.konradlorenz.kapp.report.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Authorises what a member of the community does: the three profile roles, and maintenance, which
 * is a permission added to one of them. {@code ROLE_UNASSIGNED} and {@code ROLE_GUEST} (a visitor
 * with a day pass, with no account) are refused, and so is {@code ROLE_ADMIN}, which is not
 * maintenance.
 */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasAnyRole('STUDENT','PROFESSOR','STAFF','MAINTENANCE')")
public @interface Member {
}
