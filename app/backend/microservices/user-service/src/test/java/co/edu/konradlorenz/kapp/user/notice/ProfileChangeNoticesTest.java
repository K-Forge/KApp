package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.user.domain.UserRole;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.List;

import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_ADMIN;
import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_MODERATION;
import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_PROFESSOR;
import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_STAFF;
import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_STUDENT;
import static co.edu.konradlorenz.kapp.user.domain.UserRole.ROLE_UNASSIGNED;
import static org.assertj.core.api.Assertions.assertThat;

/** What a change of roles tells the person, and what it must never put on a lock screen. */
class ProfileChangeNoticesTest {

    private static List<Notice> between(List<UserRole> before, List<UserRole> after) {
        return ProfileChangeNotices.between(before, after);
    }

    @Test
    @DisplayName("the same roles, in any order, tell nobody anything")
    void nothingChanged() {
        assertThat(between(List.of(ROLE_STAFF, ROLE_ADMIN), List.of(ROLE_ADMIN, ROLE_STAFF))).isEmpty();
    }

    @Test
    @DisplayName("a new profile role is one ROLE_CHANGED notice that names it in Spanish and leads to the profile")
    void profileRoleChanged() {
        List<Notice> notices = between(List.of(ROLE_UNASSIGNED), List.of(ROLE_PROFESSOR));
        assertThat(notices).hasSize(1);
        Notice notice = notices.get(0);
        assertThat(notice.type()).isEqualTo("ROLE_CHANGED");
        assertThat(notice.title()).isEqualTo("Tu rol cambió");
        assertThat(notice.body()).isEqualTo("Tu rol en KApp ahora es Profesor.");
        assertThat(notice.targetKind()).isEqualTo("PROFILE");
        assertThat(notice.targetId()).isNull();
    }

    @Test
    @DisplayName("a permission granted or taken away is one PERMISSIONS_CHANGED notice that does not say which")
    void permissionsChanged() {
        for (List<List<UserRole>> change : List.of(
                List.of(List.of(ROLE_STAFF), List.of(ROLE_STAFF, ROLE_ADMIN)),
                List.of(List.of(ROLE_STAFF, ROLE_ADMIN), List.of(ROLE_STAFF)),
                List.of(List.of(ROLE_STAFF, ROLE_ADMIN), List.of(ROLE_STAFF, ROLE_MODERATION)))) {
            List<Notice> notices = between(change.get(0), change.get(1));
            assertThat(notices).extracting(Notice::type).containsExactly("PERMISSIONS_CHANGED");
            assertThat(notices.get(0).body()).doesNotContain("ADMIN", "MODERATION", "admin");
        }
    }

    @Test
    @DisplayName("both at once are two notices, the role first")
    void bothChange() {
        assertThat(between(List.of(ROLE_STUDENT), List.of(ROLE_STAFF, ROLE_ADMIN)))
                .extracting(Notice::type).containsExactly("ROLE_CHANGED", "PERMISSIONS_CHANGED");
    }

    @Test
    @DisplayName("what a notice says is Spanish, short, and carries no e-mail or identifier")
    void textIsShortAndPlain() {
        for (UserRole role : List.of(ROLE_STUDENT, ROLE_PROFESSOR, ROLE_STAFF, ROLE_UNASSIGNED)) {
            Notice notice = between(List.of(role == ROLE_STUDENT ? ROLE_STAFF : ROLE_STUDENT), List.of(role)).get(0);
            assertThat(notice.title()).hasSizeLessThanOrEqualTo(80);
            assertThat(notice.body()).hasSizeLessThanOrEqualTo(240).doesNotContain("@", "ROLE_");
        }
    }

    @Test
    @DisplayName("losing the role reads naturally, not as 'ahora es Sin rol'")
    void unassignedReadsWell() {
        assertThat(between(List.of(ROLE_STUDENT), List.of(ROLE_UNASSIGNED)).get(0).body())
                .isEqualTo("Tu cuenta quedó sin rol en KApp.");
    }
}
