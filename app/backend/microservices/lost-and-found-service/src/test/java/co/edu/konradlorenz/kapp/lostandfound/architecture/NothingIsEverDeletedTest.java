package co.edu.konradlorenz.kapp.lostandfound.architecture;

import co.edu.konradlorenz.kapp.lostandfound.repository.ClaimRepository;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemRepository;
import org.junit.jupiter.api.Test;
import org.springframework.data.repository.CrudRepository;
import org.springframework.data.repository.PagingAndSortingRepository;

import java.io.IOException;
import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * The history and the objects are never removed (the contract: "no operation of this API deletes anything"). Two
 * guards: no repository can delete, and no code under {@code src/main} calls a removal. A person who needs to
 * remove something must change this test on purpose, in plain view of the review.
 */
class NothingIsEverDeletedTest {

    private static final List<Class<?>> REPOSITORIES = List.of(ItemRepository.class, ItemEventRepository.class, ClaimRepository.class);

    private static final Pattern REMOVAL = Pattern.compile(
            "\\.(remove|delete\\w*|findAndRemove|findAllAndRemove|dropCollection|drop)\\s*\\(");

    @Test
    void noRepositoryCanDelete() {
        for (Class<?> repository : REPOSITORIES) {
            assertThat(CrudRepository.class.isAssignableFrom(repository)).as(repository + " is a CrudRepository").isFalse();
            assertThat(PagingAndSortingRepository.class.isAssignableFrom(repository)).isFalse();
            for (Method method : repository.getMethods()) {
                assertThat(method.getName().toLowerCase()).as(repository.getSimpleName() + "." + method.getName())
                        .doesNotStartWith("delete").doesNotStartWith("remove");
            }
        }
    }

    @Test
    void noCodeInMainCallsARemoval() throws IOException {
        List<String> offenders = new ArrayList<>();
        try (Stream<Path> files = Files.walk(Path.of("src/main/java"))) {
            for (Path file : files.filter(f -> f.toString().endsWith(".java")).toList()) {
                String source = Files.readString(file);
                if (REMOVAL.matcher(source).find()) {
                    offenders.add(file.toString());
                }
            }
        }
        assertThat(offenders).as("main code that removes something").isEmpty();
    }
}
