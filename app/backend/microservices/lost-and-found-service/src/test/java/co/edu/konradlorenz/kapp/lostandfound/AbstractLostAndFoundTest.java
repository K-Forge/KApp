package co.edu.konradlorenz.kapp.lostandfound;

import co.edu.konradlorenz.kapp.lostandfound.place.MapBuildingView;
import co.edu.konradlorenz.kapp.lostandfound.place.MapClient;
import co.edu.konradlorenz.kapp.lostandfound.place.MapSpaceView;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import feign.FeignException;
import feign.Request;
import org.junit.jupiter.api.BeforeEach;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.testcontainers.containers.MongoDBContainer;

import java.util.Arrays;
import java.util.List;
import java.util.UUID;

import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

/**
 * Shared fixture: one MongoDB (a replica set, so transactions work) and one application context for
 * every suite. Documents are removed between tests, never the collections, so the Mongock indexes stay.
 */
@SpringBootTest
@AutoConfigureMockMvc
public abstract class AbstractLostAndFoundTest {

    public static final String ANA = "3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73";
    public static final String LUIS = "a1b2c3d4-0000-4000-8000-00000000a002";
    public static final String DESK = "c0ffee00-0000-4000-8000-00000000d001";

    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    static {
        // One instance for every subclass; Ryuk stops it when the JVM exits.
        MONGO.start();
    }

    @DynamicPropertySource
    static void mongoProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.data.mongodb.uri", MONGO::getReplicaSetUrl);
        // A secret made for this run: the repository holds none, not even a fake one.
        registry.add("kapp.lost-and-found.codes.secret", () -> UUID.randomUUID() + "-" + UUID.randomUUID());
    }

    @Autowired
    protected MockMvc mockMvc;

    @Autowired
    protected MongoTemplate mongoTemplate;

    @Autowired
    protected ObjectMapper objectMapper;

    /** The map, as a neighbour that answers: the Edificio Central with two floors and a room, and nothing else. */
    @MockitoBean
    protected MapClient mapClient;

    @BeforeEach
    protected void theMapKnowsTheEdificioCentral() {
        Mockito.reset(mapClient);
        // doThrow/doReturn, not when(...): a later stub for one code would call the broader stub and throw it.
        Mockito.doThrow(notFound("/api/map/buildings/x")).when(mapClient).building(Mockito.anyString());
        Mockito.doReturn(new MapBuildingView("EC", "Edificio Central", List.of(
                new MapBuildingView.Floor("P1", "Piso 1"), new MapBuildingView.Floor("P2", "Piso 2"))))
                .when(mapClient).building("EC");
        Mockito.doReturn(new MapBuildingView("CPC1", "CPC 1", List.of(new MapBuildingView.Floor("P1", "Piso 1"))))
                .when(mapClient).building("CPC1");
        Mockito.doThrow(notFound("/api/map/spaces/x")).when(mapClient).space(Mockito.anyString(), Mockito.anyString());
        Mockito.doReturn(new MapSpaceView("201", "Aula 201", "EC", "P2")).when(mapClient).space("201", "EC");
    }

    protected static FeignException.NotFound notFound(String url) {
        Request request = Request.create(Request.HttpMethod.GET, url, java.util.Map.of(), null,
                java.nio.charset.StandardCharsets.UTF_8, null);
        return new FeignException.NotFound("not found", request, null, null);
    }

    /** Empties what a test wrote, keeping the collections and their indexes. */
    protected void cleanData() {
        for (String name : List.of("items", "itemEvents", "codes", "codeAttempts", "claims")) {
            mongoTemplate.getCollection(name).deleteMany(new org.bson.Document());
        }
    }

    protected static RequestPostProcessor caller(String userId, String... roles) {
        return jwt()
                .jwt(b -> b.subject(userId)
                        .claim("email", userId + "@konradlorenz.edu.co")
                        .claim("roles", List.of(roles)))
                .authorities(Arrays.stream(roles)
                        .map(SimpleGrantedAuthority::new)
                        .toArray(SimpleGrantedAuthority[]::new));
    }

    protected static RequestPostProcessor student(String userId) {
        return caller(userId, "ROLE_STUDENT");
    }

    protected static RequestPostProcessor reception() {
        return caller(DESK, "ROLE_STAFF", "ROLE_RECEPTION");
    }

    protected JsonNode read(String body) throws Exception {
        return objectMapper.readTree(body);
    }
}
