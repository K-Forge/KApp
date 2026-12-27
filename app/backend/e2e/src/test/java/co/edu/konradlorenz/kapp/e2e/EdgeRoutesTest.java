package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Contracts.Operation;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.Test;

/**
 * The public edge's list of routes is decided, operation by operation, in {@code routes.json}: every operation of
 * the contracts is either {@code phone} or {@code excluded} with its reason, and nothing is there that the contracts
 * do not have. No stack is needed: it reads two files.
 */
class EdgeRoutesTest {

    private static final File ROUTES = new File(System.getenv().getOrDefault("KAPP_E2E_EDGE_ROUTES",
            "../edge/routes.json"));

    @Test
    void everyOperationIsDecidedAndNoneIsLeftOver() throws IOException {
        JsonNode decided = new ObjectMapper().readTree(ROUTES).path("operations");
        Set<String> contract = new TreeSet<>();
        for (Operation operation : Contracts.all()) {
            contract.add(operation.key());
        }
        Set<String> written = new TreeSet<>();
        decided.fieldNames().forEachRemaining(written::add);

        List<String> undecided = new ArrayList<>(contract);
        undecided.removeAll(written);
        List<String> unknown = new ArrayList<>(written);
        unknown.removeAll(contract);
        assertTrue(undecided.isEmpty(), "operations of the contracts with no decision in routes.json: " + undecided);
        assertTrue(unknown.isEmpty(), "decisions in routes.json for operations that no contract has: " + unknown);

        List<String> withoutReason = new ArrayList<>();
        for (String key : written) {
            JsonNode entry = decided.path(key);
            String access = entry.path("access").asText();
            assertTrue(access.equals("phone") || access.equals("excluded"), key + ": access is phone or excluded");
            if (access.equals("excluded") && entry.path("why").asText("").isBlank()) {
                withoutReason.add(key);
            }
        }
        assertTrue(withoutReason.isEmpty(), "excluded operations that do not say why: " + withoutReason);
    }

    @Test
    void whatTheServiceToServiceAndPasswordRoutesAreNeverOpened() throws IOException {
        JsonNode decided = new ObjectMapper().readTree(ROUTES).path("operations");
        List<String> opened = new ArrayList<>();
        decided.fields().forEachRemaining(entry -> {
            String path = entry.getKey().substring(entry.getKey().indexOf(' ') + 1);
            boolean neverPublic = path.startsWith("/internal/") || path.startsWith("/auth/admin/")
                    || path.startsWith("/actuator") || path.matches("/auth/(login|password|register|verify)(/.*)?");
            if (neverPublic && entry.getValue().path("access").asText().equals("phone")) {
                opened.add(entry.getKey());
            }
        });
        assertEquals(List.of(), opened, "routes that are never public are marked phone");
    }
}
