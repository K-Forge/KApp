package co.edu.konradlorenz.kapp.report;

import co.edu.konradlorenz.kapp.report.repository.ReportEventRepository;
import co.edu.konradlorenz.kapp.report.repository.ReportRepository;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Nothing here deletes a report or an event, an administrator's route included. A new delete anywhere in the
 * service fails this test, so it is a decision somebody has to make on purpose and not an accident.
 */
class AppendOnlyTest {

    private static final Pattern DELETES = Pattern.compile(
            "\\.(remove|deleteOne|deleteMany|findAndRemove|findAllAndRemove|dropCollection|drop)\\(|\\bdelete[A-Z]\\w*\\(");

    @Test
    void theRepositoriesOfReportsAndEventsHaveNoDeleteAndNoSave() {
        for (Class<?> repository : List.of(ReportRepository.class, ReportEventRepository.class)) {
            assertThat(Arrays.stream(repository.getMethods()).map(m -> m.getName()))
                    .as(repository.getSimpleName())
                    .noneMatch(n -> n.startsWith("delete") || n.startsWith("remove") || n.equals("save")
                            || n.equals("saveAll"));
        }
    }

    @Test
    void theOnlyDeleteInTheServiceTakesAPersonOffAReportAndNothingElse() throws IOException {
        try (Stream<Path> files = Files.walk(Path.of("src/main/java"))) {
            for (Path file : files.filter(f -> f.toString().endsWith(".java")).toList()) {
                String source = Files.readString(file);
                var found = DELETES.matcher(source);
                while (found.find()) {
                    String line = source.substring(source.lastIndexOf('\n', found.start()) + 1,
                            source.indexOf('\n', found.end()));
                    assertThat(file.getFileName().toString()).as(line).isEqualTo("AffectedService.java");
                    assertThat(source.substring(found.start(), Math.min(source.length(), found.start() + 160)))
                            .as(line).contains("StoredAffected.class");
                }
            }
        }
    }
}
