package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.user.domain.UserRole;

import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;

/**
 * The notices a change of roles deserves: one when the profile role changes, one when the set of
 * permissions does. They name the new profile role and say nothing of which permission moved:
 * a push shows on a locked phone, and what a person may open in the portal is not for a lock screen.
 */
public final class ProfileChangeNotices {

    public static final String ROLE_CHANGED = "ROLE_CHANGED";
    public static final String PERMISSIONS_CHANGED = "PERMISSIONS_CHANGED";

    private ProfileChangeNotices() {
    }

    public static List<Notice> between(List<UserRole> before, List<UserRole> after) {
        List<Notice> notices = new ArrayList<>();
        UserRole oldRole = profileRoleOf(before);
        UserRole newRole = profileRoleOf(after);
        if (newRole != null && newRole != oldRole) {
            String body = newRole == UserRole.ROLE_UNASSIGNED
                    ? "Tu cuenta quedó sin rol en KApp."
                    : "Tu rol en KApp ahora es " + label(newRole) + ".";
            notices.add(new Notice(ROLE_CHANGED, "Tu rol cambió", body, "PROFILE", null));
        }
        if (!permissionsOf(before).equals(permissionsOf(after))) {
            notices.add(new Notice(PERMISSIONS_CHANGED, "Tus permisos cambiaron",
                    "Se actualizó tu acceso al portal de KApp.", "PROFILE", null));
        }
        return notices;
    }

    private static UserRole profileRoleOf(List<UserRole> roles) {
        return roles.stream().filter(UserRole::isProfileRole).findFirst().orElse(null);
    }

    private static Set<UserRole> permissionsOf(List<UserRole> roles) {
        Set<UserRole> permissions = EnumSet.noneOf(UserRole.class);
        roles.stream().filter(r -> !r.isProfileRole() && r != UserRole.ROLE_GUEST).forEach(permissions::add);
        return permissions;
    }

    private static String label(UserRole role) {
        return switch (role) {
            case ROLE_STUDENT -> "Estudiante";
            case ROLE_PROFESSOR -> "Profesor";
            case ROLE_STAFF -> "Administrativo";
            default -> throw new IllegalArgumentException("No label for " + role);
        };
    }
}
