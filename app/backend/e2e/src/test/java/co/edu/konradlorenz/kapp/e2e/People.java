package co.edu.konradlorenz.kapp.e2e;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import co.edu.konradlorenz.kapp.e2e.Api.Session;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One signed-in person for each role the platform has, made the way they are made for real: the test sign-in
 * server says who they are, the first administrator gives the permissions, the front desk makes the visitor's
 * pass. The names are the people's, not their roles', so a failure message can say who and never show a token.
 */
final class People {

    /** Who, by role, in the order a "wrong role" check tries them. */
    final Map<String, Session> byRole = new LinkedHashMap<>();

    private People() {}

    static People make() {
        People people = new People();
        Session admin = Api.signIn("administrativo");
        people.byRole.put("ADMIN", admin);
        people.byRole.put("STUDENT", Api.signIn("estudiante"));
        people.byRole.put("PROFESSOR", Api.signIn("profesor"));
        people.byRole.put("UNASSIGNED", Api.signIn("sinrol"));
        people.byRole.put("STAFF", given(admin, "personal", "ROLE_STAFF", null));
        people.byRole.put("RECEPTION", given(admin, "recepcion", "ROLE_UNASSIGNED", "ROLE_RECEPTION"));
        people.byRole.put("MAINTENANCE", given(admin, "mantenimiento", "ROLE_UNASSIGNED", "ROLE_MAINTENANCE"));
        people.byRole.put("GUEST", visitor(admin));
        return people;
    }

    /** Signs `userName` in, has the administrator set their roles, and signs them in again to hold them. */
    private static Session given(Session admin, String userName, String profileRole, String permission) {
        Session first = Api.signIn(userName);
        String permissions = permission == null ? "[]" : "[\"" + permission + "\"]";
        Answer set = Api.put("/auth/admin/accounts/" + first.userId() + "/roles", admin.accessToken(),
                "{\"profileRole\":\"" + profileRole + "\",\"permissions\":" + permissions + "}");
        Api.expect(set, 200, "the administrator setting the roles of '" + userName + "'");
        return Api.signIn(userName);
    }

    private static Session visitor(Session admin) {
        Answer pass = Api.post("/auth/admin/visitor-passes", admin.accessToken(), "{\"notes\":\"e2e access rules\"}");
        Api.expect(pass, 201, "the administrator making a visitor's pass");
        String code = pass.json().path("code").asText();
        Answer redeemed = Api.post("/auth/visitor-passes/" + code + "/redeem", null,
                "{\"documentType\":\"CC\",\"documentNumber\":\"1000000001\",\"visitorName\":\"Visita de prueba\"}");
        Api.expect(redeemed, 200, "a visitor using a pass");
        return Api.session(redeemed);
    }
}
