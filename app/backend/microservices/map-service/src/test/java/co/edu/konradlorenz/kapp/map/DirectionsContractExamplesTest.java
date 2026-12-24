package co.edu.konradlorenz.kapp.map;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.yaml.snakeyaml.Yaml;

import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Comparator;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

/**
 * The examples of {@code GET /api/map/directions} in the contract are real answers about the surveyed campus,
 * and this keeps them so: each one is asked of the service and must come back exactly as written. When the
 * seeds or the rules change, the example is wrong until somebody rewrites it, which is the point.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class DirectionsContractExamplesTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    private static final Path CONTRACT = Path.of("../../../../docs/api/map.openapi.yaml");

    /** Example name to the query that produces it. */
    private static final Map<String, String> QUERIES = Map.of(
            "room", "to=P2-SALA-COMPUTO-1&toBuilding=MU",
            "walk", "to=P2-SALA-COMPUTO-1&toBuilding=MU&fromBuilding=BI",
            "wing", "to=405&toBuilding=EC",
            "floor", "to=P4-CLINIKLAB&toBuilding=CPC1",
            "sameBuilding", "to=201&toBuilding=EC&fromBuilding=EC&from=501");

    @Autowired
    private MockMvc mockMvc;

    @SuppressWarnings("unchecked")
    private static Map<String, Object> examples() throws Exception {
        Map<String, Object> contract;
        try (InputStream in = Files.newInputStream(CONTRACT)) {
            contract = new Yaml().load(in);
        }
        Map<String, Object> path = ((Map<String, Map<String, Object>>) contract.get("paths")).get("/api/map/directions");
        Map<String, Object> ok = (Map<String, Object>) ((Map<String, Object>) ((Map<String, Object>) path.get("get"))
                .get("responses")).get("200");
        Map<String, Object> json = (Map<String, Object>) ((Map<String, Object>) ok.get("content")).get("application/json");
        return (Map<String, Object>) json.get("examples");
    }

    @Test
    @DisplayName("every example of the contract that is about the surveyed campus is what the service answers")
    void examplesAreTheServicesAnswers() throws Exception {
        ObjectMapper mapper = new ObjectMapper();
        Comparator<JsonNode> numbers = (a, b) -> a.isNumber() && b.isNumber()
                ? Double.compare(a.doubleValue(), b.doubleValue()) : (a.equals(b) ? 0 : 1);
        Map<String, Object> examples = examples();
        for (Map.Entry<String, String> query : QUERIES.entrySet()) {
            assertThat(examples).as("the contract has the example %s", query.getKey()).containsKey(query.getKey());
            @SuppressWarnings("unchecked")
            JsonNode written = mapper.valueToTree(((Map<String, Object>) examples.get(query.getKey())).get("value"));
            String body = mockMvc.perform(get("/api/map/directions?" + query.getValue()).with(jwt()
                            .jwt(b -> b.subject("examples").claim("roles", List.of("ROLE_GUEST")))
                            .authorities(new SimpleGrantedAuthority("ROLE_GUEST"))))
                    .andReturn().getResponse().getContentAsString();
            JsonNode answered = mapper.readTree(body);
            assertThat(answered.equals(numbers, written))
                    .as("example %s:%n written  %s%n answered %s", query.getKey(), written, answered).isTrue();
        }
    }
}
