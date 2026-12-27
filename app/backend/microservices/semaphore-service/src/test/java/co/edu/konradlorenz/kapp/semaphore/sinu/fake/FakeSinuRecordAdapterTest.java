package co.edu.konradlorenz.kapp.semaphore.sinu.fake;

import co.edu.konradlorenz.kapp.common.academic.AcademicPeriod;
import co.edu.konradlorenz.kapp.semaphore.domain.Source;
import co.edu.konradlorenz.kapp.semaphore.sinu.SinuPerson;
import co.edu.konradlorenz.kapp.semaphore.sinu.SinuRecord;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.ClassPathResource;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/** The test SINU without a Spring context: the example's record, moved onto today's calendar. */
class FakeSinuRecordAdapterTest {

    private static final SinuPerson ANYONE = new SinuPerson("u", "u@konradlorenz.edu.co");

    private static FakeSinuRecordAdapter on(String instant) {
        return new FakeSinuRecordAdapter(Clock.fixed(Instant.parse(instant), ZoneId.of("America/Bogota")),
                new ObjectMapper().findAndRegisterModules(), "");
    }

    private static final String SECOND_EMAIL = "second@konradlorenz.edu.co";
    private static final SinuPerson SECOND = new SinuPerson("u2", SECOND_EMAIL);

    private static FakeSinuRecordAdapter withSecond() {
        return new FakeSinuRecordAdapter(Clock.fixed(Instant.parse("2027-02-10T15:00:00Z"), ZoneId.of("America/Bogota")),
                new ObjectMapper().findAndRegisterModules(), SECOND_EMAIL);
    }

    @Test
    @DisplayName("the second student's copy is docs/api/sinu/example-second.json, byte for byte")
    void secondCopyMatchesTheDocs() throws Exception {
        byte[] copy = new ClassPathResource(FakeSinuRecordAdapter.SECOND).getContentAsByteArray();
        byte[] docs = Files.readAllBytes(Path.of("../../../../docs/api/sinu/example-second.json"));
        assertThat(copy).as("copy docs/api/sinu/example-second.json to src/main/resources/sinu/").isEqualTo(docs);
    }

    @Test
    @DisplayName("named in the property the second student has their own level and record, same pensum, and others keep the first one's")
    void secondStudentHasTheirOwn() {
        FakeSinuRecordAdapter sinu = withSecond();
        var mine = sinu.student(SECOND).orElseThrow();
        var first = sinu.student(ANYONE).orElseThrow();
        assertThat(mine.currentLevel()).isEqualTo(3);
        assertThat(first.currentLevel()).isEqualTo(5);
        assertThat(mine.pensumCode()).isEqualTo(first.pensumCode());
        assertThat(sinu.records(SECOND)).isNotEqualTo(sinu.records(ANYONE));
        assertThat(sinu.records(SECOND)).anyMatch(r -> "PERDIDA".equals(r.status()));
    }

    @Test
    @DisplayName("without the property every student is the first one, even one with the second's e-mail")
    void withoutThePropertyNothingChanges() {
        FakeSinuRecordAdapter sinu = on("2027-02-10T15:00:00Z");
        assertThat(sinu.student(SECOND)).isEqualTo(sinu.student(ANYONE));
        assertThat(sinu.records(SECOND)).isEqualTo(sinu.records(ANYONE));
    }

    @Test
    @DisplayName("the cache keeps each person's record apart, whoever is read first")
    void cacheKeepsPeopleApart() {
        FakeSinuRecordAdapter sinu = withSecond();
        var clock = Clock.fixed(Instant.parse("2027-02-10T15:00:00Z"), ZoneId.of("America/Bogota"));
        for (boolean firstFirst : new boolean[] {true, false}) {
            var reader = new co.edu.konradlorenz.kapp.semaphore.service.StudentRecordReader(sinu, clock, java.time.Duration.ofMinutes(5));
            var order = firstFirst ? List.of(ANYONE, SECOND, ANYONE, SECOND) : List.of(SECOND, ANYONE, SECOND, ANYONE);
            for (SinuPerson who : order) {
                assertThat(reader.read(who).orElseThrow().student().currentLevel()).isEqualTo(who == ANYONE ? 5 : 3);
            }
        }
    }

    @Test
    @DisplayName("the service's copy of the example is docs/api/sinu/example.json, byte for byte")
    void copyMatchesTheDocs() throws Exception {
        byte[] copy = new ClassPathResource(FakeSinuRecordAdapter.EXAMPLE).getContentAsByteArray();
        byte[] docs = Files.readAllBytes(Path.of("../../../../docs/api/sinu/example.json"));
        assertThat(copy).as("copy docs/api/sinu/example.json to src/main/resources/sinu/").isEqualTo(docs);
    }

    @Test
    @DisplayName("every student is the invented one: program 506, pensum 1015, level 5, and it says it is test data")
    void student() {
        FakeSinuRecordAdapter sinu = on("2026-10-05T15:00:00Z");
        assertThat(sinu.source()).isEqualTo(Source.TEST);
        assertThat(sinu.student(ANYONE)).hasValueSatisfying(s -> {
            assertThat(s.programCode()).isEqualTo("506");
            assertThat(s.pensumCode()).isEqualTo("1015");
            assertThat(s.currentLevel()).isEqualTo(5);
        });
    }

    @Test
    @DisplayName("the level in progress is always the current period, whenever today is")
    void recordFollowsTheCalendar() {
        for (String[] now : new String[][]{{"2026-10-05T15:00:00Z", "20262"}, {"2027-03-01T15:00:00Z", "20271"},
                {"2028-08-15T15:00:00Z", "20282"}}) {
            List<SinuRecord> records = on(now[0]).records(ANYONE);
            assertThat(records).filteredOn(r -> r.status().equals("EN CURSO"))
                    .isNotEmpty().allSatisfy(r -> assertThat(r.period()).isEqualTo(now[1]));
        }
    }

    @Test
    @DisplayName("periods move whole semesters, across years")
    void semesters() {
        assertThat(FakeSinuRecordAdapter.semesters(AcademicPeriod.parse("20271"), AcademicPeriod.parse("20262")))
                .isEqualTo(-1);
        assertThat(FakeSinuRecordAdapter.moved("20251", -1)).isEqualTo("20242");
        assertThat(FakeSinuRecordAdapter.moved("20242", 3)).isEqualTo("20261");
        assertThat(FakeSinuRecordAdapter.moved(null, 2)).isNull();
    }

    @Test
    @DisplayName("the elective bank is the current period's, for pensum 1015 only")
    void electiveBank() {
        FakeSinuRecordAdapter sinu = on("2026-10-05T15:00:00Z");
        assertThat(sinu.electiveBank("1015", AcademicPeriod.parse("20262"))).hasSize(3);
        assertThat(sinu.electiveBank("1015", AcademicPeriod.parse("20271"))).isEmpty();
        assertThat(sinu.electiveBank("1017", AcademicPeriod.parse("20262"))).isEmpty();
    }
}
