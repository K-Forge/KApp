package co.edu.konradlorenz.kapp.notification.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Authorises {@code /api/notifications/me/**}: every member with an account, a profile role without
 * one included ({@code ROLE_UNASSIGNED} gets the notice that an administrator gave it a role).
 * {@code ROLE_GUEST}, a visitor with a day pass and no account, is refused.
 */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasAnyRole('STUDENT','PROFESSOR','STAFF','UNASSIGNED','ADMIN')")
public @interface Member {
}
