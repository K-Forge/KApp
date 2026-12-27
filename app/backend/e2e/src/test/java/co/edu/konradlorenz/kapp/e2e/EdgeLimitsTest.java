package co.edu.konradlorenz.kapp.e2e;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.io.IOException;
import java.net.Socket;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/**
 * The edge's limits per address and in all, asked of the edge in front of the echo. A caller's address is named as
 * Funnel names it, in {@code X-Forwarded-For} from the loopback; every test uses addresses of its own.
 */
class EdgeLimitsTest {

    private static final String ECHO = System.getenv("KAPP_E2E_EDGE_ECHO");

    @BeforeAll
    static void thereIsAnEdgeInFrontOfTheEcho() {
        assumeTrue(ECHO != null && !ECHO.isBlank(), "no edge in front of the echo: KAPP_E2E_EDGE_ECHO is not set");
    }

    @Test
    void anAddressThatAsksTooFastIsToldToWaitAndThenGetsIn() throws Exception {
        String refused = firstRefusal("198.51.100.1", 3000);
        assertTrue(refused.startsWith("HTTP/1.1 429"), "no 429 after the burst");
        assertTrue(refused.contains("Retry-After: 1"), "no Retry-After");
        assertTrue(refused.contains("application/json") && refused.contains("\"status\":429"), "not the JSON envelope");
        assertEquals(200, get("198.51.100.2"), "another address");
        Thread.sleep(2000);
        assertEquals(200, get("198.51.100.1"), "the same address, once it waited");
    }

    @Test
    void aCallerWithNoAddressNamedHasNoLimitOfItsOwn() throws IOException {
        assertEquals(null, firstRefusal(null, 800));
    }

    /** A known gap, written in the README: the edge answers these before its limits count anything. */
    @Test
    void aRouteThatDoesNotExistIsRefusedWithoutBeingCounted() throws IOException {
        for (int i = 0; i < 800; i++) {
            try (Socket socket = open()) {
                write(socket, "GET /no-such-route HTTP/1.1\r\nHost: edge\r\nX-Forwarded-For: 198.51.100.20\r\n"
                        + "Connection: close\r\n\r\n");
                String answer = new String(socket.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
                assertTrue(answer.startsWith("HTTP/1.1 404"), "request " + i);
            }
        }
    }

    @Test
    void requestsInFlightAreCappedPerAddressAndInAll() throws Exception {
        List<Socket> held = new ArrayList<>();
        try {
            hold(held, "198.51.100.10", 100);
            assertEquals(429, get("198.51.100.10"), "one more from an address at its cap");
            assertEquals(200, get("198.51.100.11"), "another address");
            for (int address = 12; address <= 14; address++) {
                hold(held, "198.51.100." + address, 100);
            }
            assertEquals(429, get("198.51.100.15"), "one more when everybody's cap is reached");
        } finally {
            for (Socket socket : held) {
                socket.close();
            }
        }
        Thread.sleep(1000);
        assertEquals(200, get("198.51.100.10"), "once those requests are gone");
    }

    /** Requests whose body never comes, which the edge holds open until its body timeout. */
    private static void hold(List<Socket> held, String address, int count) throws Exception {
        for (int i = 0; i < count; i++) {
            Socket socket = open();
            held.add(socket);
            write(socket, "POST /auth/refresh HTTP/1.1\r\nHost: edge\r\nX-Forwarded-For: " + address
                    + "\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n");
        }
        Thread.sleep(1000);
    }

    /** The first answer that is not a 200, or null when `count` requests in a row were let through. */
    private static String firstRefusal(String address, int count) throws IOException {
        for (int i = 0; i < count; i++) {
            String answer = answer(address);
            if (!answer.startsWith("HTTP/1.1 200")) {
                return answer;
            }
        }
        return null;
    }

    private static int get(String address) throws IOException {
        return Integer.parseInt(answer(address).substring(9, 12));
    }

    private static String answer(String address) throws IOException {
        try (Socket socket = open()) {
            write(socket, "GET /auth/health HTTP/1.1\r\nHost: edge\r\n"
                    + (address == null ? "" : "X-Forwarded-For: " + address + "\r\n") + "Connection: close\r\n\r\n");
            return new String(socket.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        }
    }

    private static Socket open() throws IOException {
        URI edge = URI.create(ECHO);
        Socket socket = new Socket(edge.getHost(), edge.getPort());
        socket.setSoTimeout(10_000);
        return socket;
    }

    private static void write(Socket socket, String request) throws IOException {
        socket.getOutputStream().write(request.getBytes(StandardCharsets.UTF_8));
        socket.getOutputStream().flush();
    }
}
