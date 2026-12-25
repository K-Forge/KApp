package co.edu.konradlorenz.kapp.lostandfound.place;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import feign.Feign;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.cloud.openfeign.support.SpringMvcContract;

import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * {@link FeignMapPort} against a real HTTP server on the loopback, with the real Feign client, because only that
 * sees the URL that is asked for. The server answers whatever the test says, whatever the path: it plays a map that
 * answers about something other than what was asked.
 */
class FeignMapPortOverHttpTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    private HttpServer server;
    private final List<String> asked = new CopyOnWriteArrayList<>();
    private volatile String buildingAnswer = "{\"code\":\"EC\",\"name\":\"Edificio Central\",\"floors\":[{\"code\":\"P2\",\"name\":\"Piso 2\"}]}";
    private volatile String spaceAnswer = "{\"code\":\"201\",\"name\":\"Aula 201\",\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}";
    private FeignMapPort port;

    @BeforeEach
    void start() throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", exchange -> {
            String target = exchange.getRequestURI().getRawPath()
                    + (exchange.getRequestURI().getRawQuery() == null ? "" : "?" + exchange.getRequestURI().getRawQuery());
            asked.add(target);
            String body = exchange.getRequestURI().getRawPath().startsWith("/api/map/spaces/") ? spaceAnswer : buildingAnswer;
            byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json");
            exchange.sendResponseHeaders(200, bytes.length);
            exchange.getResponseBody().write(bytes);
            exchange.close();
        });
        server.start();
        MapClient client = Feign.builder()
                .contract(new SpringMvcContract())
                .decoder((response, type) -> JSON.readValue(response.body().asInputStream(), JSON.constructType(type)))
                .target(MapClient.class, "http://127.0.0.1:" + server.getAddress().getPort() + "/api/map");
        port = new FeignMapPort(client);
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    @Test
    void anOrdinaryPlaceAsksForTheBuildingAndTheSpaceOfThatBuilding() {
        ResolvedPlace place = port.resolve("EC", "P2", "201");

        assertThat(place.spaceName()).isEqualTo("Aula 201");
        assertThat(asked).containsExactly("/api/map/buildings/EC", "/api/map/spaces/201?buildingCode=EC");
    }

    @Test
    void aBuildingThatComesBackWithAnotherCodeIsNotAccepted() {
        buildingAnswer = "{\"code\":\"BI\",\"name\":\"Bienestar\",\"floors\":[{\"code\":\"P2\",\"name\":\"Piso 2\"}]}";

        assertThatThrownBy(() -> port.resolve("EC", "P2", null)).isInstanceOf(MapUnavailableException.class);
    }

    @Test
    void aCodeWithASlashCannotPassForAnotherBuilding() {
        // Whatever path such a code ends up asking for, the answer is about the building EC, not about "x/EC".
        assertThatThrownBy(() -> port.resolve("x/EC", null, null)).isInstanceOf(MapUnavailableException.class);
    }

    @Test
    void aSpaceThatComesBackWithAnotherCodeOrAnotherBuildingIsNotAccepted() {
        spaceAnswer = "{\"code\":\"305\",\"name\":\"Aula 305\",\"buildingCode\":\"EC\",\"floorCode\":\"P2\"}";
        assertThatThrownBy(() -> port.resolve("EC", "P2", "201")).isInstanceOf(MapUnavailableException.class);

        spaceAnswer = "{\"code\":\"201\",\"name\":\"Aula 201\",\"buildingCode\":\"BI\",\"floorCode\":\"P2\"}";
        assertThatThrownBy(() -> port.resolve("EC", "P2", "201")).isInstanceOf(MapUnavailableException.class);
    }

    @Test
    void aSpaceOnAnotherFloorIsUnknownNotUnavailable() {
        spaceAnswer = "{\"code\":\"201\",\"name\":\"Aula 201\",\"buildingCode\":\"EC\",\"floorCode\":\"P1\"}";

        assertThatThrownBy(() -> port.resolve("EC", "P2", "201")).isInstanceOf(UnknownPlaceException.class);
    }
}
