package co.edu.konradlorenz.kapp.semaphore.migration;

import co.edu.konradlorenz.kapp.semaphore.domain.Pensum;
import co.edu.konradlorenz.kapp.semaphore.domain.PensumArea;
import co.edu.konradlorenz.kapp.semaphore.domain.PensumCourse;
import co.edu.konradlorenz.kapp.semaphore.domain.PensumStatus;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

/** The rule {@link V011_KeepThePrerequisitesBetweenSlots} adds the drawn links by, with no database. */
class PrerequisitesBetweenSlotsTest {

    private static final Map<String, String> CHAIN = Map.of("E2", "E1", "E3", "E2");

    private static PensumCourse slot(String code, List<String> prerequisites) {
        return new PensumCourse(code, "Énfasis " + code, 3, 4, 4, "A", true, prerequisites, code);
    }

    private static Pensum pensum(PensumCourse... courses) {
        return new Pensum("1017", "MATEMATICAS", "Matemáticas", "Facultad", "2019-2", PensumStatus.ACTIVE,
                12, 12, 9, List.of(new PensumArea("A", "Área", "#000000", 12, 12)), List.of(courses));
    }

    private static List<String> prerequisitesOf(Pensum p, String code) {
        return p.findByPensumItemCode(code).orElseThrow().prerequisites();
    }

    @Test
    @DisplayName("the drawn links are added where the items still have none")
    void addsTheChain() {
        Pensum out = V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(
                pensum(slot("E1", List.of()), slot("E2", List.of()), slot("E3", List.of())), CHAIN, true);

        assertThat(prerequisitesOf(out, "E1")).isEmpty();
        assertThat(prerequisitesOf(out, "E2")).containsExactly("E1");
        assertThat(prerequisitesOf(out, "E3")).containsExactly("E2");
    }

    @Test
    @DisplayName("an item somebody gave its own prerequisites is left alone")
    void leavesEditedItemsAlone() {
        Pensum edited = pensum(slot("E1", List.of()), slot("E2", List.of("E1", "X")), slot("E3", List.of()));
        Pensum out = V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(edited, CHAIN, true);

        assertThat(prerequisitesOf(out, "E2")).containsExactly("E1", "X");
        assertThat(prerequisitesOf(out, "E3")).containsExactly("E2");
    }

    @Test
    @DisplayName("a pensum that lost the item to require changes nothing there, and a second run changes nothing")
    void missingSourceAndIdempotent() {
        Pensum withoutE1 = pensum(slot("E2", List.of()));
        assertThat(V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(withoutE1, CHAIN, true))
                .isSameAs(withoutE1);

        Pensum once = V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(
                pensum(slot("E1", List.of()), slot("E2", List.of())), CHAIN, true);
        assertThat(V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(once, CHAIN, true)).isSameAs(once);
    }

    @Test
    @DisplayName("the way back removes only the exact prerequisite that was added")
    void rollbackRemovesOnlyWhatWasAdded() {
        Pensum added = pensum(slot("E1", List.of()), slot("E2", List.of("E1")), slot("E3", List.of("E2", "X")));
        Pensum out = V011_KeepThePrerequisitesBetweenSlots.withPrerequisites(added, CHAIN, false);

        assertThat(prerequisitesOf(out, "E2")).isEmpty();
        assertThat(prerequisitesOf(out, "E3")).containsExactly("E2", "X");
    }
}
