package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.temporal.TemporalAdjusters;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * The professor, from the sign-in to the room of a class they teach.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ProfessorJourneyTest {

    private Session professor;
    private Session student;
    private Session admin;

    @BeforeAll
    void signIn() {
        professor = Api.signIn("profesor");
        student = Api.signIn("estudiante");
        admin = Api.signIn("administrativo");
    }

    @Test
    void signsInAsAProfessorAndReadsTheirOwnProfile() {
        assertTrue(professor.has("ROLE_PROFESSOR"), "The professor's token must carry ROLE_PROFESSOR");
        assertFalse(professor.has("ROLE_STUDENT"));
        assertFalse(professor.has("ROLE_ADMIN"));
        Api.expect(Api.get("/api/users/me", professor.accessToken()), 200, "the professor reading their profile");
    }

    /** The test SINU's professor teaches some of the sections of its example student, and no others. */
    @Test
    void theTimetableIsTheSectionsTheyTeach() {
        JsonNode mine = schedule(professor);
        JsonNode theirs = schedule(student);
        assertTrue(mine.path("sections").size() > 0, "The professor teaches something");
        assertTrue(mine.path("sections").size() < theirs.path("sections").size(), "Not every section of the student's");
        Set<String> teachers = new HashSet<>();
        for (JsonNode section : mine.path("sections")) {
            teachers.add(section.path("professor").asText());
        }
        assertEquals(1, teachers.size(), "Every section is taught by the same person");
        assertTrue(mine.path("programCode").isNull() || mine.path("programCode").isMissingNode(),
                "A professor's timetable names no program");
    }

    @Test
    void opensTheRoomOfAClassTheyTeach() {
        LocalDate day = null;
        for (JsonNode section : schedule(professor).path("sections")) {
            for (JsonNode meeting : section.path("meetings")) {
                DayOfWeek weekday = DayOfWeek.valueOf(meeting.path("dayOfWeek").asText());
                for (JsonNode range : meeting.path("periods")) {
                    LocalDate first = LocalDate.parse(range.path("from").asText()).with(TemporalAdjusters.nextOrSame(weekday));
                    if (day == null && !first.isAfter(LocalDate.parse(range.path("to").asText()))) {
                        day = first;
                    }
                }
            }
        }
        if (day == null) {
            fail("No meeting of the professor's sections has dates");
        }
        Answer classes = Api.get("/api/schedule/me/day?date=" + day, professor.accessToken());
        Api.expect(classes, 200, "the professor reading a day with classes");
        for (JsonNode one : classes.json()) {
            String room = one.path("room").asText("");
            String building = one.path("buildingCode").asText("");
            if (!one.path("room").isNull() && !room.isBlank() && !one.path("buildingCode").isNull() && !building.isBlank()) {
                Rooms.open(professor, building, room);
                return;
            }
        }
        fail("No class of that day names a room and a building");
    }

    private static JsonNode schedule(Session who) {
        Answer answer = Api.get("/api/schedule/me", who.accessToken());
        Api.expect(answer, 200, "reading the schedule of the current period");
        return answer.json();
    }
}
