package co.edu.konradlorenz.kapp.lostandfound.notice;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** The fixtures of the notice suites: objects and claims written straight to the database, and Reception's calls. */
abstract class AbstractNoticeTest extends AbstractLostAndFoundTest {

    static final String FINDER = "finder-0000-4000-8000-000000000001";
    static final String THIRD = "third-00-0000-4000-8000-000000000003";
    static final String WORDS = "Es mío, un llavero azul con tres llaves y un muñeco de goma verde.";
    static final String REASON = "Dice azul y el objeto es negro, secreto del motivo.";
    static final Instant T0 = Instant.parse("2026-12-20T12:00:00Z");

    @BeforeEach
    void cleanAll() {
        cleanData();
        mongoTemplate.getCollection("notificationOutbox").deleteMany(new Document());
    }

    void item(String id, ItemStatus status) {
        mongoTemplate.insert(new StoredItem(id, "KEYS", "Llavero del finder", "EC", "Edificio Central", "P2", "Piso 2",
                null, null, T0, "2026-12-20", status, FINDER, "finder@konradlorenz.edu.co", T0));
    }

    void claim(String id, String itemId, String who, String status, Integer slot) {
        Date at = Date.from(T0.plusSeconds(3600));
        Document d = new Document("_id", id).append("itemId", itemId).append("claimantId", who)
                .append("claimantEmail", who + "@konradlorenz.edu.co").append("description", WORDS)
                .append("status", status).append("attempt", 1).append("createdAt", at).append("updatedAt", at);
        if (slot != null) {
            d.append("slot", slot);
        }
        mongoTemplate.getCollection("claims").insertOne(d);
    }

    MvcResult act(String claimId, String action, RequestPostProcessor who) throws Exception {
        var request = post("/api/lost-and-found/reception/claims/" + claimId + "/" + action).with(who);
        if (!action.equals("confirm")) {
            request = request.contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"" + REASON + "\"}");
        }
        return mockMvc.perform(request).andReturn();
    }

    List<Document> outbox() {
        return mongoTemplate.getCollection("notificationOutbox").find().into(new ArrayList<>());
    }
}
