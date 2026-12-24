package co.edu.konradlorenz.kapp.semaphore.service;

import co.edu.konradlorenz.kapp.common.error.ApiError;
import co.edu.konradlorenz.kapp.common.error.BusinessRuleException;
import co.edu.konradlorenz.kapp.semaphore.domain.PensumCourse;
import co.edu.konradlorenz.kapp.semaphore.domain.WeeklyHours;
import co.edu.konradlorenz.kapp.semaphore.web.dto.PensumAreaDto;
import co.edu.konradlorenz.kapp.semaphore.web.dto.PensumCourseDto;
import co.edu.konradlorenz.kapp.semaphore.web.dto.PensumDto;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * The cross-field rules {@code PensumDto}'s bean validation cannot see on its own, because each one
 * depends on more than one field or on a sibling item in the same document. The catalog import, the
 * only write the catalog takes, runs every pensum of a file through it before anything is saved.
 */
@Component
public class PensumValidator {

    /**
     * @throws BusinessRuleException with one {@link ApiError.FieldIssue} per violation,
     *                                naming the offending item by its position, so an
     *                                admin UI can point at the exact row
     */
    public void validate(PensumDto dto) {
        List<ApiError.FieldIssue> issues = new ArrayList<>();

        Set<String> areaCodes = dto.areas().stream().map(PensumAreaDto::code).collect(Collectors.toSet());
        // Prerequisites name any item of the pensum by its item code, a slot included: what fills a
        // slot is not known until the student fills it, but the order between slots is, because the
        // plan prints it. A slot counts as passed when the course that filled it is.
        Set<String> itemCodes = dto.courses().stream()
                .map(PensumCourseDto::pensumItemCode)
                .collect(Collectors.toSet());

        List<PensumCourseDto> courses = dto.courses();
        for (int i = 0; i < courses.size(); i++) {
            PensumCourseDto course = courses.get(i);
            String prefix = "courses[%d]".formatted(i);

            if (!areaCodes.contains(course.area())) {
                issues.add(new ApiError.FieldIssue(prefix + ".area",
                        "'%s' is not one of the declared areas".formatted(course.area())));
            }
            // A plan prints whole hours or halves and nothing else, so a 4.3 is a
            // transcription slip. Caught here rather than by an annotation because bean
            // validation has no "multiple of" for a decimal.
            if (!WeeklyHours.isValid(course.weeklyHours())) {
                issues.add(new ApiError.FieldIssue(prefix + ".weeklyHours",
                        "must be a whole number of hours or a half, such as 4 or 4.5"));
            }
            if (course.totalHours() != null
                    && course.totalHours() != Math.round(
                            course.weeklyHours() * PensumCourse.WEEKS_PER_SEMESTER)) {
                issues.add(new ApiError.FieldIssue(prefix + ".totalHours",
                        "must equal weeklyHours * %d when supplied".formatted(PensumCourse.WEEKS_PER_SEMESTER)));
            }
            for (String prerequisite : course.prerequisites()) {
                if (prerequisite.equals(course.pensumItemCode())) {
                    issues.add(new ApiError.FieldIssue(prefix + ".prerequisites",
                            "'%s' cannot require itself".formatted(prerequisite)));
                } else if (!itemCodes.contains(prerequisite)) {
                    issues.add(new ApiError.FieldIssue(prefix + ".prerequisites",
                            "'%s' is not an item of this pensum".formatted(prerequisite)));
                }
            }
        }

        if (!issues.isEmpty()) {
            throw new BusinessRuleException("Pensum failed validation", issues);
        }
    }
}
