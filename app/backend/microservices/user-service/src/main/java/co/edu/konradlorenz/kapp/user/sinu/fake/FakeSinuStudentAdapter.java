package co.edu.konradlorenz.kapp.user.sinu.fake;

import co.edu.konradlorenz.kapp.user.sinu.SinuStudent;
import co.edu.konradlorenz.kapp.user.sinu.SinuStudentPort;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.io.ClassPathResource;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.util.Optional;

/**
 * The test SINU: every student is the invented student of {@code docs/api/sinu/example.json} -
 * Ingeniería de Sistemas, pensum 1015, level 5 - the same one schedule-service and semaphore-service
 * serve, so a student's profile, timetable and semáforo agree.
 */
@Component
@ConditionalOnProperty(name = "kapp.sinu.adapter", havingValue = "fake", matchIfMissing = true)
public class FakeSinuStudentAdapter implements SinuStudentPort {

    /** The example's own copy, which a test keeps identical to docs/api/sinu/example.json. */
    static final String EXAMPLE = "sinu/example.json";

    /** The second invented student, kept apart from the example: only a stack that names their e-mail serves it. */
    static final String SECOND = "sinu/example-second.json";

    private final SinuStudent student;
    private final SinuStudent second;
    private final String secondEmail;

    /**
     * @param secondStudentEmail the e-mail of the second invented student, or empty, which is the default: then
     *                           everybody is the first one. Only a stack that tests two people apart sets it.
     */
    public FakeSinuStudentAdapter(ObjectMapper json, @Value("${kapp.sinu.fake.second-student-email:}") String secondStudentEmail) {
        this.student = read(json, EXAMPLE);
        this.secondEmail = secondStudentEmail == null ? "" : secondStudentEmail.trim();
        this.second = this.secondEmail.isEmpty() ? null : read(json, SECOND);
    }

    private static SinuStudent read(ObjectMapper json, String resource) {
        try (InputStream in = new ClassPathResource(resource).getInputStream()) {
            Person p = json.readValue(in, Example.class).person();
            return new SinuStudent(p.programCode(), p.programName(), p.pensumCode(), p.currentLevel());
        } catch (IOException e) {
            throw new UncheckedIOException("Could not read the test SINU's student " + resource, e);
        }
    }

    @Override
    public Optional<SinuStudent> student(String userId, String email) {
        return Optional.of(second != null && secondEmail.equalsIgnoreCase(email) ? second : student);
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record Example(Person person) {
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    record Person(String programCode, String programName, String pensumCode, int currentLevel) {
    }
}
