package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;

/** The comparators tried on made-up answers, to see that they do catch a leak: they need no stack. */
class LeaksTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    private static Answer answer(int status, String body) throws Exception {
        return new Answer(status, JSON.readTree(body), body);
    }

    @Test
    void anAnswerThatChangesWithAnotherPersonsNameIsNotTheSame() throws Exception {
        Answer plain = answer(200, "{\"courses\":[{\"code\":\"B1\"}]}");
        Answer leaked = answer(200, "{\"courses\":[{\"code\":\"A1\"},{\"code\":\"A2\"}]}");
        assertFalse(Leaks.same(plain, leaked));
        assertTrue(Leaks.same(plain, answer(200, "{\"courses\":[{\"code\":\"B1\"}]}")));
        assertFalse(Leaks.same(plain, answer(403, "{\"courses\":[{\"code\":\"B1\"}]}")));
    }

    @Test
    void aSharedAnswerThatNamesTheAuthorIsCaught() throws Exception {
        List<String> a = List.of("3f8a1c2e-7b4d", "lucia.torres@example.org");
        assertTrue(Leaks.mentions(answer(200, "[{\"id\":1,\"reporter\":\"lucia.torres@example.org\"}]"), a));
        assertTrue(Leaks.mentions(answer(200, "[{\"owner\":\"3f8a1c2e-7b4d\"}]"), a));
        assertFalse(Leaks.mentions(answer(200, "[{\"id\":1,\"mine\":false}]"), a));
    }

    @Test
    void personalFieldsAreFoundAtAnyDepthAndEmptyAnswersHaveNoContent() throws Exception {
        assertEquals(Set.of("claimantEmail", "userId"),
                Leaks.personalKeys(answer(200, "{\"items\":[{\"claimantEmail\":\"x\",\"item\":{\"userId\":\"1\",\"categoryName\":\"k\"}}]}").json()));
        assertFalse(Leaks.hasContent(answer(200, "{\"items\":[],\"nextCursor\":null}").json()));
        assertFalse(Leaks.hasContent(answer(200, "[]").json()));
        assertTrue(Leaks.hasContent(answer(200, "{\"items\":[{\"id\":1}]}").json()));
    }
}
