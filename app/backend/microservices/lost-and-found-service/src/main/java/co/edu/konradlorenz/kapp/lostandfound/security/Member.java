package co.edu.konradlorenz.kapp.lostandfound.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Authorises what a member of the community does: the three profile roles and Reception, which
 * hands objects in and sees the list like anybody. {@code ROLE_UNASSIGNED} (the directory has not
 * said who the person is) and {@code ROLE_GUEST} (a visitor with a day pass) are refused: an
 * object is given back to someone the university knows. {@code ROLE_ADMIN} is not Reception.
 */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasAnyRole('STUDENT','PROFESSOR','STAFF','RECEPTION')")
public @interface Member {
}
