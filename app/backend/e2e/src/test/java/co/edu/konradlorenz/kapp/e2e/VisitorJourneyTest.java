package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.time.Instant;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * A visitor, from the pass the front desk makes to the campus map, and what a visit does not open. A pass is used
 * once and its session ends with it. Every refusal is asked next to the same request by whoever may make it.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class VisitorJourneyTest {

    private static final long ONE_DAY = 24 * 3600;

    private Session admin;
    private Session student;
    private String code;
    private Answer redeemed;
    private Session visitor;

    @BeforeAll
    void theFrontDeskMakesAPassAndTheVisitorUsesIt() {
        admin = Api.signIn("administrativo");
        student = Api.signIn("estudiante");
        code = newPass();
        redeemed = redeem(code, "1000000002", "Visita del recorrido");
        Api.expect(redeemed, 200, "a visitor using a pass");
        visitor = Api.session(redeemed);
    }

    @Test
    void thePassOpensTheMap() {
        assertTrue(visitor.has("ROLE_GUEST"), "The visit must carry ROLE_GUEST");
        assertEquals(1, visitor.roles().size(), "and nothing else");
        Answer buildings = Api.get("/api/map/buildings", visitor.accessToken());
        Api.expect(buildings, 200, "the visitor listing the buildings");
        assertTrue(buildings.json().size() > 0, "The map has buildings");
    }

    @Test
    void theRestIsNotTheirs() {
        for (String path : List.of("/api/users/me", "/api/semaphore/me", "/api/schedule/me")) {
            Api.expect(Api.get(path, student.accessToken()), 200, "a student asking " + path);
            Api.expect(Api.get(path, visitor.accessToken()), 403, "a visitor asking " + path);
        }
        AdminDesk.refuses(visitor, admin);
    }

    @Test
    void aPassIsUsedOnce() {
        // Somebody else, with their own document, who only has the code.
        Api.expect(redeem(code, "1000000003", "Otra persona"), 409, "another person using the same pass");
    }

    @Test
    void theVisitCannotBeMadeLongerThanThePass() throws IOException {
        JsonNode tokens = redeemed.json();
        assertTrue(tokens.path("refreshToken").isNull() || tokens.path("refreshToken").isMissingNode(),
                "A visit gets nothing to renew itself with");
        assertTrue(tokens.path("expiresIn").asLong() <= ONE_DAY, "It says it lasts a day at most");
        JsonNode claims = new ObjectMapper().readTree(Base64.getUrlDecoder().decode(visitor.accessToken().split("\\.")[1]));
        assertTrue(claims.path("exp").asLong() <= Instant.now().getEpochSecond() + ONE_DAY,
                "and the token itself ends within that day");
        // The session's own token is not a way to another one: it is not even the shape of a token that renews.
        Api.expect(Api.refresh(visitor.accessToken()), 400, "renewing with the visit's access token");
    }

    @Test
    void aPassTheFrontDeskTakesBackDoesNotWork() {
        String taken = newPass();
        Api.expect(Api.delete("/auth/admin/visitor-passes/" + taken, admin.accessToken()), 204, "taking back a pass not yet used");
        Api.expect(redeem(taken, "1000000004", "Visita revocada"), 404, "using a pass that was taken back");
        // One already used is the record of a visit: it is not taken back.
        Api.expect(Api.delete("/auth/admin/visitor-passes/" + code, admin.accessToken()), 409, "taking back a used pass");
    }

    private String newPass() {
        Answer pass = Api.post("/auth/admin/visitor-passes", admin.accessToken(), "{\"notes\":\"e2e visitor\"}");
        Api.expect(pass, 201, "the administrator making a visitor's pass");
        return pass.json().path("code").asText();
    }

    private static Answer redeem(String code, String document, String name) {
        return Api.post("/auth/visitor-passes/" + code + "/redeem", null,
                "{\"documentType\":\"CC\",\"documentNumber\":\"" + document + "\",\"visitorName\":\"" + name + "\"}");
    }
}
