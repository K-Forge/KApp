package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import java.util.List;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

/**
 * A visitor, from the pass the front desk makes to the campus map, and what a visit does not open. Every refusal is asked next to the same request by whoever may make it.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class VisitorJourneyTest {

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
