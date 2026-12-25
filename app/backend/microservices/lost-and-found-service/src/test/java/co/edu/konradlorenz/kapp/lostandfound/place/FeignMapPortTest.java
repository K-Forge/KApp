package co.edu.konradlorenz.kapp.lostandfound.place;

import feign.FeignException;
import feign.Request;
import feign.RetryableException;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;

import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class FeignMapPortTest {

    private final MapClient map = Mockito.mock(MapClient.class);
    private final FeignMapPort port = new FeignMapPort(map);

    private static Request request() {
        return Request.create(Request.HttpMethod.GET, "/api/map/x", Map.of(), null, StandardCharsets.UTF_8, null);
    }

    private void theMapKnowsEc() {
        Mockito.when(map.building("EC")).thenReturn(new MapBuildingView("EC", "Edificio Central",
                List.of(new MapBuildingView.Floor("P2", "Piso 2"), new MapBuildingView.Floor("P3", "Piso 3"))));
    }

    @Test
    void namesTheBuildingTheFloorAndTheSpace() {
        theMapKnowsEc();
        Mockito.when(map.space("201", "EC")).thenReturn(new MapSpaceView("201", "Aula 201", "EC", "P2"));

        assertThat(port.resolve("EC", null, null))
                .isEqualTo(new ResolvedPlace("EC", "Edificio Central", null, null, null, null));
        assertThat(port.resolve("EC", "P2", null).floorName()).isEqualTo("Piso 2");
        assertThat(port.resolve("EC", "P2", "201"))
                .isEqualTo(new ResolvedPlace("EC", "Edificio Central", "P2", "Piso 2", "201", "Aula 201"));
    }

    @Test
    void aCodeTheMapDoesNotKnowIsUnknownAndSaysWhichField() {
        theMapKnowsEc();
        Mockito.when(map.building("XX")).thenThrow(new FeignException.NotFound("no", request(), null, null));
        Mockito.when(map.space("999", "EC")).thenThrow(new FeignException.NotFound("no", request(), null, null));
        Mockito.when(map.space("301", "EC")).thenReturn(new MapSpaceView("301", "Aula 301", "EC", "P3"));

        assertThatThrownBy(() -> port.resolve("XX", null, null))
                .isInstanceOfSatisfying(UnknownPlaceException.class, e -> assertThat(e.field()).isEqualTo("place.buildingCode"));
        assertThatThrownBy(() -> port.resolve("EC", "P9", null))
                .isInstanceOfSatisfying(UnknownPlaceException.class, e -> assertThat(e.field()).isEqualTo("place.floorCode"));
        assertThatThrownBy(() -> port.resolve("EC", "P2", "999"))
                .isInstanceOfSatisfying(UnknownPlaceException.class, e -> assertThat(e.field()).isEqualTo("place.spaceCode"));
        assertThatThrownBy(() -> port.resolve("EC", "P2", "301"))
                .isInstanceOfSatisfying(UnknownPlaceException.class, e -> assertThat(e.field()).isEqualTo("place.spaceCode"));
    }

    @Test
    void anythingButANotFoundMeansTheMapCannotSay() {
        // doThrow, not when(...): calling the stubbed method inside when() would throw the previous stub.
        Mockito.doThrow(new RetryableException(-1, "refused", Request.HttpMethod.GET, new Date(), request()))
                .when(map).building("EC");
        assertThatThrownBy(() -> port.resolve("EC", null, null)).isInstanceOf(MapUnavailableException.class);

        Mockito.doThrow(new FeignException.InternalServerError("boom", request(), null, null)).when(map).building("EC");
        assertThatThrownBy(() -> port.resolve("EC", null, null)).isInstanceOf(MapUnavailableException.class);

        Mockito.doThrow(new FeignException.Unauthorized("no token", request(), null, null)).when(map).building("EC");
        assertThatThrownBy(() -> port.resolve("EC", null, null)).isInstanceOf(MapUnavailableException.class);

        Mockito.reset(map);
        assertThatThrownBy(() -> port.resolve("EC", null, null)).isInstanceOf(MapUnavailableException.class); // null answer
    }
}
