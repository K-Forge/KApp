package co.edu.konradlorenz.kapp.report.notice;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.bson.Document;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.reset;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * The notices on, with a stub standing in for notification-service: what each move tells the author, that the text
 * holds neither the description nor the reason, and that the notice and the move are one transaction.
 */
@TestPropertySource(properties = {"kapp.report.outbox.poll=1h", "kapp.internal.token=test-internal-token-4d7a90"})
class NoticesOnTest extends AbstractReportTest {

    private static final String BASE = "/api/damage-reports/";
    private static final String TEXT = "Las lámparas del pasillo del piso 2 llevan una semana apagadas.";
    private static final String REASON = "El texto nombra a una persona. Vuelve a enviarlo sin el nombre.";

    private static final List<JsonNode> CALLS = new CopyOnWriteArrayList<>();
    private static final HttpServer STUB = startStub();

    private static HttpServer startStub() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/internal/notifications", exchange -> {
                CALLS.add(new ObjectMapper().readTree(
                        new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
                exchange.sendResponseHeaders(201, -1);
                exchange.close();
            });
            server.start();
            return server;
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    @DynamicPropertySource
    static void notificationAddress(DynamicPropertyRegistry registry) {
        registry.add("kapp.report.notification-service-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
    }

    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @MockitoSpyBean
    private NotificationOutbox notificationOutbox;

    @Autowired
    private NotificationDispatcher dispatcher;

    @BeforeEach
    void clean() {
        cleanData();
        reset(notificationOutbox);
        CALLS.clear();
    }

    private String sent(String user) throws Exception {
        String body = "{\"categoryCode\":\"LIGHTING\",\"description\":\"" + TEXT
                + "\",\"place\":{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}}";
        var created = mockMvc.perform(post(BASE + "reports").contentType(MediaType.APPLICATION_JSON)
                .content(body).with(student(user))).andReturn().getResponse();
        assertThat(created.getStatus()).isEqualTo(201);
        return read(created.getContentAsString()).get("id").asText();
    }

    private int maint(String id, String action) throws Exception {
        var request = post(BASE + "maintenance/reports/" + id + "/" + action).with(maintenance());
        if (action.equals("dismiss")) {
            request.contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"" + REASON + "\"}");
        }
        return mockMvc.perform(request).andReturn().getResponse().getStatus();
    }

    private List<Document> outbox() {
        return mongoTemplate.getCollection("notificationOutbox").find().into(new ArrayList<>());
    }

    @Test
    @DisplayName("validating, starting and resolving each tell the author once, with the category and the place")
    void eachMoveTellsTheAuthor() throws Exception {
        String id = sent(ANA);
        for (String action : List.of("validate", "start", "resolve")) {
            assertThat(maint(id, action)).isEqualTo(200);
        }

        assertThat(outbox()).extracting(d -> d.getString("type"))
                .containsExactlyInAnyOrder("REPORT_VALIDATED", "REPORT_STARTED", "REPORT_RESOLVED");
        for (Document message : outbox()) {
            assertThat(message.getString("userId")).isEqualTo(ANA);
            assertThat(message.getString("targetKind")).isEqualTo("REPORT");
            assertThat(message.getString("targetId")).isEqualTo(id);
            assertThat(message.getString("body")).contains("Edificio Central", "Piso 2").doesNotContain("lámparas");
        }

        assertThat(dispatcher.runOnce()).isEqualTo(3);
        assertThat(CALLS).allSatisfy(c -> assertThat(c.get("idempotencyKey").asText()).startsWith("damage-reports:"));
        assertThat(dispatcher.runOnce()).as("a sent message is not sent again").isZero();
    }

    @Test
    @DisplayName("a dismissal tells the author to read the reason in the app, without the reason")
    void aDismissalKeepsItsReasonOutOfTheNotice() throws Exception {
        String id = sent(ANA);
        assertThat(maint(id, "dismiss")).isEqualTo(200);

        assertThat(outbox()).hasSize(1);
        Document message = outbox().get(0);
        assertThat(message.getString("type")).isEqualTo("REPORT_DISMISSED");
        assertThat(message.getString("title") + message.getString("body"))
                .contains("ver el motivo").doesNotContain("nombra", "lámparas");
    }

    @Test
    @DisplayName("a withdrawal and a refused move tell nobody")
    void nothingToTell() throws Exception {
        String id = sent(ANA);
        assertThat(maint(id, "resolve")).isEqualTo(409);
        assertThat(mockMvc.perform(post(BASE + "reports/" + id + "/withdraw").with(student(ANA))).andReturn()
                .getResponse().getStatus()).isEqualTo(200);

        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("if the notice cannot be saved, the report does not move")
    void theMoveAndItsNoticeAreOneTransaction() throws Exception {
        String id = sent(ANA);
        doThrow(new IllegalStateException("outbox down")).when(notificationOutbox).add(anyString(), anyString(), any());

        assertThat(maint(id, "validate")).isEqualTo(500);

        assertThat(mongoTemplate.getCollection("reports").find(new Document("_id", id)).first().getString("status"))
                .isEqualTo("REPORTED");
        assertThat(mongoTemplate.getCollection("reportOutbox").countDocuments()).isZero();
        assertThat(outbox()).isEmpty();
    }
}
