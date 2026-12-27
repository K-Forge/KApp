package co.edu.konradlorenz.kapp.e2e;

import co.edu.konradlorenz.kapp.e2e.Api.Answer;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.Collection;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/** The comparisons OwnershipTest relies on, apart from the stack so a unit test can try them on made-up answers. */
final class Leaks {

    private Leaks() {}

    /** The same status and the same body: what B must get with or without A's name in the request. */
    static boolean same(Answer x, Answer y) {
        return x.status() == y.status() && x.json().equals(y.json());
    }

    /** Whether an answer says any of these values anywhere, whatever the field is called. */
    static boolean mentions(Answer answer, Collection<String> values) {
        for (String value : values) {
            if (!value.isBlank() && answer.raw().contains(value)) {
                return true;
            }
        }
        return false;
    }

    /** Names of fields that say who somebody is, found at any depth. */
    static Set<String> personalKeys(JsonNode node) {
        Set<String> found = new TreeSet<>();
        collect(node, found);
        return found;
    }

    private static void collect(JsonNode node, Set<String> found) {
        if (node.isObject()) {
            for (Map.Entry<String, JsonNode> field : node.properties()) {
                if (isPersonal(field.getKey())) {
                    found.add(field.getKey());
                }
                collect(field.getValue(), found);
            }
        } else if (node.isArray()) {
            node.forEach(item -> collect(item, found));
        }
    }

    private static boolean isPersonal(String key) {
        String k = key.toLowerCase();
        return k.endsWith("mail") || k.equals("fullname") || k.equals("displayname") || k.equals("givenname")
                || k.equals("familyname") || k.equals("firstname") || k.equals("lastname") || k.equals("username")
                || k.equals("visitorname") || k.equals("claimantname") || k.startsWith("document") || k.startsWith("phone")
                || k.equals("code") || k.endsWith("code") && (k.contains("delivery") || k.contains("handin"))
                || k.equals("userid") || k.equals("claimantid") || k.equals("handedinby") || k.equals("reporterid") || k.equals("reportedbyid")
                || k.equals("authorid") || k.equals("ownerid") || k.equals("password") || k.equals("passwordhash")
                || k.equals("refreshtoken") || k.equals("accesstoken") || k.equals("token") || k.equals("tokenhash")
                || k.equals("secret") || k.equals("idtoken");
    }

    /** Something to look at: an object with fields, or a list with an item somewhere in it. */
    static boolean hasContent(JsonNode body) {
        if (body.isArray()) {
            return body.size() > 0;
        }
        if (!body.isObject() || body.size() == 0) {
            return false;
        }
        boolean hasList = false;
        for (Map.Entry<String, JsonNode> field : body.properties()) {
            if (field.getValue().isArray()) {
                hasList = true;
                if (field.getValue().size() > 0) {
                    return true;
                }
            }
        }
        return !hasList;
    }
}
