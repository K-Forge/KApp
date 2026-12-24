package co.edu.konradlorenz.kapp.notification;

import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.testcontainers.containers.MongoDBContainer;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;

import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

/**
 * Shared fixture: one MongoDB and one application context for every suite. The documents are removed
 * between tests, never the collections, so the Mongock indexes (the unique key, the TTL) stay.
 */
@SpringBootTest
@AutoConfigureMockMvc
@TestPropertySource(properties = "kapp.internal.token=" + AbstractNotificationTest.INTERNAL_TOKEN)
public abstract class AbstractNotificationTest {

    public static final String INTERNAL_TOKEN = "test-internal-token-4d7a90";

    public static final String ANA = "3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73";
    public static final String LUIS = "a1b2c3d4-0000-4000-8000-00000000a002";

    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    static {
        // One instance for every subclass; Ryuk stops it when the JVM exits.
        MONGO.start();
    }

    @DynamicPropertySource
    static void mongoProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.data.mongodb.uri", MONGO::getReplicaSetUrl);
    }

    @Autowired
    protected MockMvc mockMvc;

    @Autowired
    protected MongoTemplate mongoTemplate;

    @Autowired
    protected ObjectMapper objectMapper;

    @BeforeEach
    void clearNotifications() {
        mongoTemplate.remove(new Query(), StoredNotification.class);
    }

    protected static RequestPostProcessor caller(String userId, String... roles) {
        return jwt()
                .jwt(b -> b.subject(userId)
                        .claim("email", userId + "@konradlorenz.edu.co")
                        .claim("roles", List.of(roles)))
                .authorities(java.util.Arrays.stream(roles)
                        .map(SimpleGrantedAuthority::new)
                        .toArray(SimpleGrantedAuthority[]::new));
    }

    protected static RequestPostProcessor student(String userId) {
        return caller(userId, "ROLE_STUDENT");
    }

    /** A stored notification with every field a test does not care about filled in. */
    protected StoredNotification seed(String id, String userId, Instant createdAt, boolean read) {
        Instant at = createdAt.truncatedTo(ChronoUnit.MILLIS);
        return mongoTemplate.insert(new StoredNotification(id, userId, "key-" + id, "ROLE_CHANGED",
                "ACCOUNT", "Tu rol cambió", "Un administrador te asignó el rol de Profesor.",
                "PROFILE", null, read, read ? at : null, at, at.plus(90, ChronoUnit.DAYS)));
    }

    protected JsonNode read(String body) throws Exception {
        return objectMapper.readTree(body);
    }
}
