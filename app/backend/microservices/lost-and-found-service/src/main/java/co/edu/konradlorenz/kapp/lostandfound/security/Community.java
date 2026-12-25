package co.edu.konradlorenz.kapp.lostandfound.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * What the members of the community do with objects: hand them in, see the list, claim. The three profile roles; a
 * member who is also in Reception has a profile role as well. {@code ROLE_UNASSIGNED} and {@code ROLE_GUEST} are
 * refused, and so is {@code ROLE_ADMIN} alone.
 */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasAnyRole('STUDENT','PROFESSOR','STAFF')")
public @interface Community {
}
