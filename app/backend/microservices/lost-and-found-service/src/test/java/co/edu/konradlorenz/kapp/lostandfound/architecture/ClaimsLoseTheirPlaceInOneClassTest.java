package co.edu.konradlorenz.kapp.lostandfound.architecture;

import co.edu.konradlorenz.kapp.lostandfound.repository.ItemRepository;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * A claim that ends gives its {@code slot} back, and that happens in exactly one place, {@code ClaimTransitions}, so a
 * step that ends claims in a new way cannot forget it. Items are never written whole: a save would erase
 * {@code claimsSent}.
 */
class ClaimsLoseTheirPlaceInOneClassTest {

    @Test
    void onlyClaimTransitionsRemovesTheSlot() throws IOException {
        List<String> offenders = new ArrayList<>();
        try (Stream<Path> files = Files.walk(Path.of("src/main/java"))) {
            for (Path file : files.filter(f -> f.toString().endsWith(".java")).toList()) {
                String source = Files.readString(file);
                boolean touches = source.contains("unset(\"slot\")") || source.contains("$unset");
                if (touches && !file.getFileName().toString().equals("ClaimTransitions.java")) {
                    offenders.add(file.toString());
                }
            }
        }
        assertThat(offenders).as("code that takes a slot away outside ClaimTransitions").isEmpty();
    }

    @Test
    void anItemCannotBeSavedWhole() {
        for (Method method : ItemRepository.class.getMethods()) {
            assertThat(method.getName()).as("ItemRepository." + method.getName()).isNotIn("save", "saveAll");
        }
    }
}
