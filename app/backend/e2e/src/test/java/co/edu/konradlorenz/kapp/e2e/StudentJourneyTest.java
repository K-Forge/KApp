package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.temporal.TemporalAdjusters;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.junit.jupiter.api.TestMethodOrder;

/**
 * The student, from the sign-in to the room of a class on the map, through the gateway, the way the app goes.
 *
 * <p>What it checks is the seams: the token auth-service issues is the one semaphore, schedule and map accept;
 * the plan is the student's and nobody else's; the room the timetable names is a space the map has. Each of
 * those services passes its own tests alone (the lesson of S13); none of those tests cross a service.
 *
 * <p>It can run twice on the same stack: the plan it creates carries a name of its own, is read again, and is
 * deleted at the end, even when something fails on the way.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class StudentJourneyTest {

    private static final String PLAN_PREFIX = "e2e ";

    private Session student;
    private Session other;
    private final List<String> plansToDelete = new ArrayList<>();
    private String pensumCode;
    private int currentLevel;
    private String planId;

    @BeforeAll
    void signIn() {
        student = Api.signIn("estudiante");
        other = Api.signIn("estudiante2");
        // A run that died halfway left its plan behind; the limit is ten per pensum.
        Answer mine = Api.get("/api/semaphore/me/plans", student.accessToken());
        if (mine.status() == 200) {
            for (JsonNode plan : mine.json()) {
                if (plan.path("name").asText().startsWith(PLAN_PREFIX)) {
                    Api.delete("/api/semaphore/me/plans/" + plan.path("id").asText(), student.accessToken());
                }
            }
        }
    }

    @AfterAll
    void cleanUp() {
        for (String id : plansToDelete) {
            Api.delete("/api/semaphore/me/plans/" + id, student.accessToken());
        }
    }

    @Test
    @Order(1)
    void signsInThroughTheGatewayAsAStudent() {
        assertTrue(student.has("ROLE_STUDENT"), "The student's token must carry ROLE_STUDENT");
        assertFalse(student.accessToken().isBlank());
        assertFalse(student.refreshToken().isBlank());
        assertNotEquals(student.userId(), other.userId(), "Two test students must be two accounts");
        // The token is good at a service behind the gateway, not only at auth-service.
        Api.expect(Api.get("/api/semaphore/me", student.accessToken()), 200, "reading the semáforo with the token auth-service issued");
    }

    @Test
    @Order(2)
    void refusesARequestWithoutATokenOrWithABadOne() {
        for (String path : List.of("/api/semaphore/me", "/api/schedule/me/week", "/api/map/buildings")) {
            Api.expect(Api.get(path, null), 401, "asking " + path + " without a token");
            Api.expect(Api.get(path, "not.a.token"), 401, "asking " + path + " with a token that is not one");
        }
    }

    @Test
    @Order(3)
    void renewsTheSessionAndTheUsedRefreshTokenStopsWorking() {
        // Its own sign-in: replaying a used refresh token revokes the whole family, so it cannot be the main session.
        Session fresh = Api.signIn("estudiante");
        Answer renewed = Api.refresh(fresh.refreshToken());
        Api.expect(renewed, 200, "renewing with a refresh token that had not been used");
        Session second = Api.session(renewed);
        assertNotEquals(fresh.refreshToken(), second.refreshToken(), "The refresh token must rotate");
        Api.expect(Api.get("/api/semaphore/me", second.accessToken()), 200, "reading the semáforo with the renewed access token");
        // The new one works: renew once more with it.
        Answer third = Api.refresh(second.refreshToken());
        Api.expect(third, 200, "renewing with the refresh token the first renewal gave");
        // The first one was used: it is refused, and that is read as a stolen copy.
        Api.expect(Api.refresh(fresh.refreshToken()), 401, "renewing again with a refresh token that was already used");
    }

    @Test
    @Order(4)
    void readsTheSemaphoreFromTheTestSinu() {
        Answer me = Api.get("/api/semaphore/me", student.accessToken());
        Api.expect(me, 200, "reading the semáforo");
        JsonNode body = me.json();
        assertEquals("TEST", body.path("source").asText(), "The data must say it is the test SINU's");
        pensumCode = body.path("pensumCode").asText();
        currentLevel = body.path("currentLevel").asInt();
        assertFalse(pensumCode.isBlank());
        assertTrue(body.path("courses").size() > 0, "The semáforo must list the pensum's items");

        Answer summary = Api.get("/api/semaphore/me/summary", student.accessToken());
        Api.expect(summary, 200, "reading the summary");
        assertTrue(summary.json().path("totalCredits").asInt() > 0);
    }

    @Test
    @Order(5)
    void plansAnElectiveFromTheBankAndReadsItBack() {
        Answer me = Api.get("/api/semaphore/me", student.accessToken());
        Api.expect(me, 200, "reading the semáforo for the plan");
        List<String> pending = new ArrayList<>();
        for (JsonNode course : me.json().path("courses")) {
            if ("PENDING".equals(course.path("status").asText())) {
                pending.add(course.path("pensumItemCode").asText());
            }
        }
        Answer slots = Api.get("/api/catalog/pensums/" + enc(pensumCode) + "/courses?isElectiveSlot=true", student.accessToken());
        Api.expect(slots, 200, "listing the pensum's elective slots");
        String slot = null;
        for (JsonNode item : slots.json()) {
            if (pending.contains(item.path("pensumItemCode").asText())) {
                slot = item.path("pensumItemCode").asText();
                break;
            }
        }
        if (slot == null) {
            fail("The student has no pending elective slot to plan; the test SINU's record or the pensum changed");
        }
        Answer bank = Api.get("/api/catalog/pensums/" + enc(pensumCode) + "/electives", student.accessToken());
        Api.expect(bank, 200, "reading the elective bank");
        String elective = null;
        for (JsonNode offering : bank.json()) {
            JsonNode fills = offering.path("slots");
            boolean fitsSlot = fills.size() == 0;
            for (JsonNode s : fills) {
                fitsSlot |= slot.equals(s.asText());
            }
            if (fitsSlot) {
                elective = offering.path("sinuCode").asText();
                break;
            }
        }
        if (elective == null) {
            fail("The elective bank has no course for the slot " + slot + "; it is empty for the current period or the slots changed");
        }

        String name = PLAN_PREFIX + UUID.randomUUID().toString().substring(0, 8);
        Answer created = Api.post("/api/semaphore/me/plans", student.accessToken(), "{\"name\":\"" + name + "\",\"pensumCode\":\"" + pensumCode + "\"}");
        Api.expect(created, 201, "creating a plan");
        planId = created.json().path("id").asText();
        plansToDelete.add(planId);

        int level = Math.min(12, currentLevel + 1);
        Answer placed = Api.put("/api/semaphore/me/plans/" + planId + "/placements/" + enc(slot), student.accessToken(),
                "{\"plannedLevel\":" + level + ",\"electiveSinuCode\":\"" + elective + "\"}");
        Api.expect(placed, 200, "placing the elective in the plan");

        // Read again, as the app does when it reopens: the elective is still there and still offered.
        Answer again = Api.get("/api/semaphore/me/plans/" + planId, student.accessToken());
        Api.expect(again, 200, "reading the plan again");
        JsonNode placement = null;
        for (JsonNode p : again.json().path("placements")) {
            if (slot.equals(p.path("pensumItemCode").asText())) {
                placement = p;
            }
        }
        assertTrue(placement != null, "The plan must hold the placement it was given");
        assertEquals(level, placement.path("plannedLevel").asInt());
        assertEquals(elective, placement.path("electiveSinuCode").asText());
        assertTrue(placement.path("electiveOffered").asBoolean(), "The elective must be one the bank offers");
    }

    @Test
    @Order(6)
    void anotherStudentCannotSeeThePlan() {
        if (planId == null) {
            fail("There is no plan from the previous step to look for");
        }
        // 404, not 403: a 403 would confirm that the id exists.
        Api.expect(Api.get("/api/semaphore/me/plans/" + planId, other.accessToken()), 404, "another student reading the plan");
        Api.expect(Api.delete("/api/semaphore/me/plans/" + planId, other.accessToken()), 404, "another student deleting the plan");
        Answer theirs = Api.get("/api/semaphore/me/plans", other.accessToken());
        Api.expect(theirs, 200, "the other student listing their plans");
        for (JsonNode plan : theirs.json()) {
            assertNotEquals(planId, plan.path("id").asText(), "The other student's list must not hold this plan");
        }
        // The test SINU serves every student the same record, so this says the PLANS are separate, not the records.
    }

    @Test
    @Order(7)
    void opensTheRoomOfAClassOnTheMap() {
        // The current week is read for what it must always be: a week of seven days, empty in a recess.
        Answer current = Api.get("/api/schedule/me/week", student.accessToken());
        Api.expect(current, 200, "reading the timetable of the current week");
        assertEquals(7, current.json().path("days").size(), "The current week must name its seven days");

        // The week with classes comes from the timetable's own dates, never from a date written here, so the
        // test passes on any day of the year: it asks for a day inside one of the meetings' ranges.
        Answer schedule = Api.get("/api/schedule/me", student.accessToken());
        Api.expect(schedule, 200, "reading the schedule of the current period");
        LocalDate day = null;
        for (JsonNode section : schedule.json().path("sections")) {
            for (JsonNode meeting : section.path("meetings")) {
                DayOfWeek weekday = DayOfWeek.valueOf(meeting.path("dayOfWeek").asText());
                for (JsonNode range : meeting.path("periods")) {
                    LocalDate from = LocalDate.parse(range.path("from").asText());
                    LocalDate to = LocalDate.parse(range.path("to").asText());
                    LocalDate candidate = from.with(TemporalAdjusters.nextOrSame(weekday));
                    if (day == null && !candidate.isAfter(to)) {
                        day = candidate;
                    }
                }
            }
        }
        if (day == null) {
            fail("The schedule of period '" + schedule.json().path("period").asText() + "' has no meeting with dates, so no week has classes");
        }
        Answer week = Api.get("/api/schedule/me/week?date=" + day, student.accessToken());
        Api.expect(week, 200, "reading the timetable of a week with classes");
        LocalDate weekStart = LocalDate.parse(week.json().path("weekStart").asText());
        LocalDate weekEnd = LocalDate.parse(week.json().path("weekEnd").asText());
        assertEquals(DayOfWeek.MONDAY, weekStart.getDayOfWeek(), "The week must start on a Monday");
        assertEquals(weekStart.plusDays(6), weekEnd, "The week must end six days after it starts");
        assertTrue(!day.isBefore(weekStart) && !day.isAfter(weekEnd), "The week asked for must contain the date asked for");
        JsonNode days = week.json().path("days");
        JsonNode chosen = null;
        int classes = 0;
        int withRoom = 0;
        int withBuilding = 0;
        for (JsonNode oneDay : days) {
            for (JsonNode occurrence : oneDay) {
                classes++;
                if (!occurrence.path("room").asText("").isBlank()) {
                    withRoom++;
                }
                if (!occurrence.path("buildingCode").asText("").isBlank()) {
                    withBuilding++;
                }
                if (chosen == null && !occurrence.path("room").isNull() && !occurrence.path("room").asText("").isBlank()
                        && !occurrence.path("buildingCode").asText("").isBlank()) {
                    chosen = occurrence;
                }
            }
        }
        if (classes == 0) {
            fail("The week of " + weekStart + ", inside the period's own dates, has no classes");
        }
        if (chosen == null) {
            fail(diagnoseMissingBuilding(schedule.json()) + " None of the " + classes + " classes of the week names a room and a building (" + withRoom + " name a room, "
                    + withBuilding + " a building), so there is no room to open");
        }
        String building = chosen.path("buildingCode").asText();
        String room = chosen.path("room").asText();

        Answer found = Api.get("/api/map/spaces/search?q=" + enc(room) + "&buildingCode=" + enc(building), student.accessToken());
        Api.expect(found, 200, "searching the map for the room of a class");
        JsonNode space = null;
        for (JsonNode candidate : found.json().path("content")) {
            if (room.equals(candidate.path("doorCode").asText()) && building.equals(candidate.path("buildingCode").asText())) {
                space = candidate;
            }
        }
        if (space == null) {
            fail("The timetable puts a class in room '" + room + "' of building '" + building + "' and the map has no space with that door code there");
        }
        Answer detail = Api.get("/api/map/spaces/" + enc(space.path("code").asText()) + "?buildingCode=" + enc(building), student.accessToken());
        Api.expect(detail, 200, "opening the space of the class's room");
        assertFalse(detail.json().path("floor").isMissingNode(), "The space's answer must carry its floor");
        assertFalse(detail.json().path("building").isMissingNode(), "The space's answer must carry its building");
    }

    @Test
    @Order(8)
    void deletesThePlanItMade() {
        if (planId == null) {
            fail("There is no plan from the earlier steps to delete");
        }
        Api.expect(Api.delete("/api/semaphore/me/plans/" + planId, student.accessToken()), 204, "deleting the plan");
        plansToDelete.remove(planId);
        Api.expect(Api.get("/api/semaphore/me/plans/" + planId, student.accessToken()), 404, "reading the plan after deleting it");
    }

    /** Says, without quoting any data, whether the map lists the sede the timetable names. */
    private String diagnoseMissingBuilding(JsonNode schedule) {
        String sede = "";
        for (JsonNode section : schedule.path("sections")) {
            sede = section.path("sede").asText("");
            break;
        }
        Answer buildings = Api.get("/api/map/buildings", student.accessToken());
        int listed = 0;
        int withSedes = 0;
        int keyed = 0;
        int centralFields = -1;
        boolean match = false;
        if (buildings.status() == 200) {
            for (JsonNode building : buildings.json()) {
                listed++;
                if (building.has("sinuSedes")) {
                    keyed++;
                }
                if ("EC".equals(building.path("code").asText())) {
                    centralFields = building.size();
                }
                for (JsonNode one : building.path("sinuSedes")) {
                    withSedes++;
                    match |= sede.trim().equals(one.asText("").trim());
                }
            }
        }
        return "[the map answered " + buildings.status() + " with " + listed + " building(s), " + withSedes
                + " sede name(s), " + keyed + " carry the sinuSedes field, building EC has " + centralFields
                + " fields; the timetable's sede is " + (sede.isBlank() ? "blank" : "named") + " and "
                + (match ? "IS" : "is NOT") + " among them]";
    }

    private static String enc(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
