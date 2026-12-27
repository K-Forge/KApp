package co.edu.konradlorenz.kapp.e2e;

import co.edu.konradlorenz.kapp.e2e.Api.Session;
import java.util.List;

/** What only an administrator does, asked by somebody else right after the administrator. */
final class AdminDesk {

    private AdminDesk() {}

    static void refuses(Session who, Session admin) {
        for (String path : List.of("/api/users", "/auth/admin/visitor-passes")) {
            Api.expect(Api.get(path, admin.accessToken()), 200, "the administrator asking " + path);
            Api.expect(Api.get(path, who.accessToken()), 403, "somebody else asking " + path);
        }
        // An empty building: the administrator gets as far as being told it is not valid, and nothing is written.
        Api.expect(Api.post("/api/map/buildings", admin.accessToken(), "{}"), 400, "the administrator sending an empty building");
        Api.expect(Api.post("/api/map/buildings", who.accessToken(), "{}"), 403, "somebody else writing on the map");
    }
}
