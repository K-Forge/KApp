package co.edu.konradlorenz.kapp.lostandfound.security;

import org.springframework.security.access.prepost.PreAuthorize;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/** What only Reception does. {@code ROLE_ADMIN} is not Reception: it administers accounts, not other people's objects. */
@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
@PreAuthorize("hasRole('RECEPTION')")
public @interface Reception {
}
