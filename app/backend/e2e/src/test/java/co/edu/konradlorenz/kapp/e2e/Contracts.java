package co.edu.konradlorenz.kapp.e2e;

import java.io.File;
import java.io.FileReader;
import java.io.Reader;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.yaml.snakeyaml.Yaml;

/** The operations of docs/api/*.openapi.yaml: what the platform promises, read from the files and not from a copy. */
final class Contracts {

    /** One operation. `roles` is its `x-roles`; `open` is `security: []`; `developmentOnly` is `x-development-only`. */
    record Operation(String method, String path, List<String> roles, boolean open, boolean multipart,
                     boolean developmentOnly) {
        String key() {
            return method + " " + path;
        }
    }

    private static final List<String> METHODS = List.of("get", "post", "put", "patch", "delete");

    private Contracts() {}

    @SuppressWarnings("unchecked")
    private static boolean takesAnUpload(Map<String, Object> operation) {
        Object body = operation.get("requestBody");
        if (!(body instanceof Map<?, ?> map) || !(map.get("content") instanceof Map<?, ?> content)) {
            return false;
        }
        return content.containsKey("multipart/form-data");
    }

    @SuppressWarnings("unchecked")
    static List<Operation> all() {
        String dir = System.getenv().getOrDefault("KAPP_E2E_DOCS", "../../../docs/api");
        File[] files = new File(dir).listFiles((d, name) -> name.endsWith(".openapi.yaml"));
        if (files == null || files.length == 0) {
            throw new AssertionError("No contract files in '" + dir + "'; set KAPP_E2E_DOCS to docs/api");
        }
        List<Operation> operations = new ArrayList<>();
        for (File file : files) {
            try (Reader reader = new FileReader(file)) {
                Map<String, Object> contract = new Yaml().load(reader);
                Map<String, Object> paths = (Map<String, Object>) contract.get("paths");
                for (Map.Entry<String, Object> path : paths.entrySet()) {
                    Map<String, Object> item = (Map<String, Object>) path.getValue();
                    for (String method : METHODS) {
                        Map<String, Object> operation = (Map<String, Object>) item.get(method);
                        if (operation == null) {
                            continue;
                        }
                        Object roles = operation.get("x-roles");
                        Object security = operation.get("security");
                        operations.add(new Operation(method.toUpperCase(), path.getKey(),
                                roles == null ? List.of() : List.copyOf((List<String>) roles),
                                security instanceof List<?> list && list.isEmpty(),
                                takesAnUpload(operation), Boolean.TRUE.equals(operation.get("x-development-only"))));
                    }
                }
            } catch (java.io.IOException e) {
                throw new AssertionError("Could not read " + file.getName());
            }
        }
        operations.sort(java.util.Comparator.comparing(Operation::key));
        return operations;
    }
}
