package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import com.fasterxml.jackson.databind.JsonNode;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** Sending a report: the place the map confirmed, what comes back, and the limits the database keeps. */
class CreateReportTest extends AbstractReportTest {

    private static final String PATH = "/api/damage-reports/reports";
    private static final String TEXT = "Las lámparas del pasillo del piso 2 llevan una semana apagadas.";

    @BeforeEach
    void clean() {
        cleanData();
    }

    private MvcResult send(String user, String category, String place, String text) throws Exception {
        var node = objectMapper.createObjectNode();
        node.put("categoryCode", category);
        node.put("description", text);
        node.set("place", objectMapper.readTree(place));
        return mockMvc.perform(post(PATH).contentType(MediaType.APPLICATION_JSON)
                .content(node.toString()).with(student(user))).andReturn();
    }

    private MvcResult send(String user, String category) throws Exception {
        return send(user, category, "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}", TEXT);
    }

    private long stored() {
        return mongoTemplate.getCollection("reports").countDocuments();
    }

    @Test
    void theAuthorGetsTheReportBackWithTheNamesTheMapGaveAndNothingAboutWhoSentIt() throws Exception {
        MvcResult created = send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\",\"spaceCode\":\"201\"}", TEXT);

        assertThat(created.getResponse().getStatus()).isEqualTo(201);
        String body = created.getResponse().getContentAsString();
        JsonNode report = read(body);
        assertThat(report.get("status").asText()).isEqualTo("REPORTED");
        assertThat(report.get("categoryName").asText()).isEqualTo("Iluminación");
        assertThat(report.get("place").get("buildingName").asText()).isEqualTo("Edificio Central");
        assertThat(report.get("place").get("floorName").asText()).isEqualTo("Piso 2");
        assertThat(report.get("place").get("spaceName").asText()).isEqualTo("Aula 201");
        assertThat(report.get("affectedCount").asInt()).isEqualTo(1);
        assertThat(report.get("mine").asBoolean()).isTrue();
        assertThat(report.get("affectedByMe").asBoolean()).isTrue();
        assertThat(report.get("description").asText()).isEqualTo(TEXT);
        assertThat(report.get("dismissalReason").isNull()).isTrue();
        // Nothing in the whole answer says who reported, by e-mail or by account.
        assertThat(body).doesNotContain("@").doesNotContain(ANA).doesNotContainIgnoringCase("email")
                .doesNotContainIgnoringCase("reportedBy");
        assertThat(report.fieldNames()).toIterable().containsExactlyInAnyOrder("id", "status", "categoryCode",
                "categoryName", "place", "reportedOn", "affectedCount", "mine", "affectedByMe", "description",
                "dismissalReason");
    }

    @Test
    void theReportAndItsFirstEventAreStoredTogether() throws Exception {
        send(ANA, "LIGHTING");

        assertThat(stored()).isEqualTo(1);
        Document event = mongoTemplate.getCollection("reportEvents").find().first();
        assertThat(event.getString("type")).isEqualTo("REPORTED");
        assertThat(event.getString("toStatus")).isEqualTo("REPORTED");
        assertThat(event.getString("actorId")).isEqualTo(ANA);
        assertThat(mongoTemplate.getCollection("reportQuota").find().first().getInteger("open")).isEqualTo(1);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_STUDENT", "ROLE_PROFESSOR", "ROLE_STAFF", "ROLE_MAINTENANCE"})
    void membersAndMaintenanceMaySend(String role) throws Exception {
        var node = objectMapper.createObjectNode().put("categoryCode", "LIGHTING").put("description", TEXT);
        node.set("place", objectMapper.readTree("{\"buildingCode\":\"EC\"}"));
        int status = mockMvc.perform(post(PATH).contentType(MediaType.APPLICATION_JSON).content(node.toString())
                .with(caller(ANA, role))).andReturn().getResponse().getStatus();
        assertThat(status).isEqualTo(201);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ROLE_UNASSIGNED", "ROLE_GUEST", "ROLE_ADMIN"})
    void aPersonTheUniversityDoesNotKnowIsRefused(String role) throws Exception {
        var node = objectMapper.createObjectNode().put("categoryCode", "LIGHTING").put("description", TEXT);
        node.set("place", objectMapper.readTree("{\"buildingCode\":\"EC\"}"));
        int status = mockMvc.perform(post(PATH).contentType(MediaType.APPLICATION_JSON).content(node.toString())
                .with(caller(ANA, role))).andReturn().getResponse().getStatus();
        assertThat(status).isEqualTo(403);
        assertThat(stored()).isZero();
    }

    @Test
    void anInvalidFormIsA400AndStoresNothing() throws Exception {
        assertThat(send(ANA, "BOILER").getResponse().getStatus()).isEqualTo(400);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\"}", "corto").getResponse().getStatus()).isEqualTo(400);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\"}", "          " + "x".repeat(3)).getResponse().getStatus())
                .as("spaces do not count").isEqualTo(400);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\"}", "x".repeat(501)).getResponse().getStatus()).isEqualTo(400);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\"}", "Una línea\u0007con un carácter de control")
                .getResponse().getStatus()).isEqualTo(400);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\",\"spaceCode\":\"201\"}", TEXT).getResponse().getStatus())
                .as("a space needs its floor").isEqualTo(400);
        assertThat(stored()).isZero();
        assertThat(mongoTemplate.getCollection("reportQuota").countDocuments()).isZero();
    }

    @Test
    void aPlaceTheMapDoesNotKnowIsA400NamingTheFieldAndStoresNothing() throws Exception {
        MvcResult building = send(ANA, "LIGHTING", "{\"buildingCode\":\"ZZ\"}", TEXT);
        assertThat(building.getResponse().getStatus()).isEqualTo(400);
        assertThat(building.getResponse().getContentAsString()).contains("place.buildingCode");

        MvcResult floor = send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\",\"floorCode\":\"P9\"}", TEXT);
        assertThat(floor.getResponse().getStatus()).isEqualTo(400);
        assertThat(floor.getResponse().getContentAsString()).contains("place.floorCode");

        MvcResult space = send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\",\"floorCode\":\"P1\",\"spaceCode\":\"201\"}", TEXT);
        assertThat(space.getResponse().getStatus()).as("201 is on P2").isEqualTo(400);
        assertThat(stored()).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"../x", "EC/../x", "a/b", "EC%2F..", "EC x", "EC?x=1", "-EC"})
    void aCodeThatIsNotTheMapsKindIsA400AndTheMapIsNeverAsked(String code) throws Exception {
        for (String place : List.of("{\"buildingCode\":" + objectMapper.writeValueAsString(code) + "}",
                "{\"buildingCode\":\"EC\",\"floorCode\":" + objectMapper.writeValueAsString(code) + "}",
                "{\"buildingCode\":\"EC\",\"floorCode\":\"P2\",\"spaceCode\":" + objectMapper.writeValueAsString(code) + "}")) {
            MvcResult result = send(ANA, "LIGHTING", place, TEXT);
            assertThat(result.getResponse().getStatus()).as(place).isEqualTo(400);
            assertThat(result.getResponse().getContentAsString()).contains("place.");
        }
        Mockito.verifyNoInteractions(mapClient);
        assertThat(stored()).isZero();
    }

    @Test
    void lineBreaksAndTabsBecomeSpacesAndAnyOtherControlCharacterIsStillA400() throws Exception {
        MvcResult typed = send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\"}",
                "Las lámparas del pasillo\r\nllevan una semana\napagadas.\tUrge arreglarlas.");

        assertThat(typed.getResponse().getStatus()).isEqualTo(201);
        assertThat(read(typed.getResponse().getContentAsString()).get("description").asText())
                .isEqualTo("Las lámparas del pasillo llevan una semana apagadas. Urge arreglarlas.");
        assertThat(mongoTemplate.getCollection("reports").find().first().getString("description"))
                .doesNotContain("\n").doesNotContain("\r").doesNotContain("\t");
        assertThat(send(LUIS, "LIGHTING", "{\"buildingCode\":\"EC\"}", "Texto con un escape\u001b dentro de él")
                .getResponse().getStatus()).isEqualTo(400);
        assertThat(send(LUIS, "LIGHTING", "{\"buildingCode\":\"EC\"}", "Un retorno\rsuelto en el texto")
                .getResponse().getStatus()).as("a lone carriage return is still a control").isEqualTo(400);
    }

    @Test
    void aMapThatDoesNotAnswerIsA503WithRetryAfterAndNothingIsStoredUnchecked() throws Exception {
        Mockito.doThrow(new IllegalStateException("the map is down")).when(mapClient).building(Mockito.anyString());

        MvcResult result = send(ANA, "LIGHTING");

        assertThat(result.getResponse().getStatus()).isEqualTo(503);
        assertThat(result.getResponse().getHeader("Retry-After")).isNotBlank();
        assertThat(stored()).isZero();
        assertThat(mongoTemplate.getCollection("reportEvents").countDocuments()).isZero();
        assertThat(mongoTemplate.getCollection("reportQuota").countDocuments()).isZero();
    }

    @Test
    void theSameDamageTwiceIsA409AndAnotherPlaceOrCategoryIsNot() throws Exception {
        assertThat(send(ANA, "LIGHTING").getResponse().getStatus()).isEqualTo(201);
        assertThat(send(ANA, "LIGHTING").getResponse().getStatus()).isEqualTo(409);
        assertThat(send(ANA, "ELECTRICAL").getResponse().getStatus()).as("another category").isEqualTo(201);
        assertThat(send(ANA, "LIGHTING", "{\"buildingCode\":\"EC\",\"floorCode\":\"P1\"}", TEXT).getResponse().getStatus())
                .as("another floor").isEqualTo(201);
        assertThat(send(LUIS, "LIGHTING").getResponse().getStatus()).as("another person").isEqualTo(201);
        assertThat(stored()).isEqualTo(4);
        assertThat(mongoTemplate.getCollection("reportQuota").find(new Document("_id", ANA)).first().getInteger("open"))
                .as("the refused one did not count as open").isEqualTo(3);
    }

    @Test
    void theDatabaseItselfRefusesASecondOpenReportOfTheSameDamage() {
        Instant now = Instant.now();
        StoredReport first = new StoredReport("r-1", "LIGHTING", "uno", "EC", "Edificio Central", "P2", "Piso 2", null,
                null, "2026-12-25", ReportStatus.REPORTED, ANA, "a@x", now, now, 1, "key-1");
        mongoTemplate.insert(first);
        StoredReport second = new StoredReport("r-2", "LIGHTING", "dos", "EC", "Edificio Central", "P2", "Piso 2", null,
                null, "2026-12-25", ReportStatus.REPORTED, ANA, "a@x", now, now, 1, "key-1");

        assertThatThrownBy(() -> mongoTemplate.insert(second)).isInstanceOf(DuplicateKeyException.class);

        StoredReport closed = new StoredReport("r-3", "LIGHTING", "tres", "EC", "Edificio Central", "P2", "Piso 2", null,
                null, "2026-12-25", ReportStatus.RESOLVED, ANA, "a@x", now, now, 1, null);
        mongoTemplate.insert(closed);
        mongoTemplate.insert(new StoredReport("r-4", "LIGHTING", "cuatro", "EC", "Edificio Central", "P2", "Piso 2", null,
                null, "2026-12-25", ReportStatus.RESOLVED, ANA, "a@x", now, now, 1, null));
    }

    @Test
    void twoIdenticalRequestsAtOnceMakeOneReportAndOneConflict() throws Exception {
        List<Integer> statuses = atOnce(() -> send(ANA, "LIGHTING"), () -> send(ANA, "LIGHTING"));

        Collections.sort(statuses);
        assertThat(statuses).containsExactly(201, 409);
        assertThat(stored()).isEqualTo(1);
        assertThat(mongoTemplate.getCollection("reportQuota").find().first().getInteger("open")).isEqualTo(1);
    }

    @Test
    void tenOpenReportsAndTwoDifferentRequestsAtOnceNeverMakeEleven() throws Exception {
        mongoTemplate.getCollection("reportQuota").insertOne(new Document("_id", ANA).append("open", 9));

        List<Integer> statuses = atOnce(() -> send(ANA, "LIGHTING"), () -> send(ANA, "PLUMBING"));

        Collections.sort(statuses);
        assertThat(statuses).containsExactly(201, 409);
        assertThat(stored()).isEqualTo(1);
        assertThat(mongoTemplate.getCollection("reportQuota").find().first().getInteger("open")).isEqualTo(10);
        assertThat(send(ANA, "FURNITURE").getResponse().getStatus()).isEqualTo(409);
    }

    @Test
    void theSixthReportInADayIsA429WithRetryAfterAndARefusedFormDoesNotSpendOne() throws Exception {
        for (String category : List.of("LIGHTING", "ELECTRICAL", "PLUMBING", "FURNITURE")) {
            assertThat(send(ANA, category).getResponse().getStatus()).isEqualTo(201);
        }
        assertThat(send(ANA, "LIGHTING").getResponse().getStatus()).as("a conflict").isEqualTo(409);
        assertThat(send(ANA, "BOILER").getResponse().getStatus()).as("a 400").isEqualTo(400);
        assertThat(send(ANA, "CLIMATE").getResponse().getStatus()).as("the fifth is still allowed").isEqualTo(201);

        MvcResult sixth = send(ANA, "CLEANING");

        assertThat(sixth.getResponse().getStatus()).isEqualTo(429);
        long retry = Long.parseLong(sixth.getResponse().getHeader("Retry-After"));
        assertThat(retry).isBetween(1L, 24L * 3600L);
        assertThat(stored()).isEqualTo(5);
        assertThat(mongoTemplate.getCollection("reportQuota").find().first().getInteger("open"))
                .as("the refused one left nothing raised").isEqualTo(5);
        assertThat(send(LUIS, "CLEANING").getResponse().getStatus()).as("the limit is per account").isEqualTo(201);
    }

    @Test
    void noTextAndNoEmailInTheLogLine() {
        Instant now = Instant.now();
        StoredReport report = new StoredReport("r-1", "LIGHTING", "texto secreto", "EC", "Edificio Central", null, null,
                null, null, "2026-12-25", ReportStatus.REPORTED, ANA, "ana@konradlorenz.edu.co", now, now, 1, "k");
        assertThat(report.toString()).doesNotContain("secreto").doesNotContain("@");
    }

    /** Runs the calls on separate threads, released together, and returns the HTTP status of each. */
    private List<Integer> atOnce(Call... calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.length);
        CountDownLatch ready = new CountDownLatch(calls.length);
        CountDownLatch go = new CountDownLatch(1);
        try {
            List<Future<Integer>> futures = new ArrayList<>();
            for (Call call : calls) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    return call.run().getResponse().getStatus();
                }));
            }
            ready.await();
            go.countDown();
            List<Integer> statuses = new ArrayList<>();
            for (Future<Integer> future : futures) {
                statuses.add(future.get());
            }
            return statuses;
        } finally {
            pool.shutdownNow();
        }
    }

    @FunctionalInterface
    private interface Call {
        MvcResult run() throws Exception;
    }
}
