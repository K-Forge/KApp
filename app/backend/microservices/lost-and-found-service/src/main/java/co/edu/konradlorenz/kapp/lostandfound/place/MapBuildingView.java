package co.edu.konradlorenz.kapp.lostandfound.place;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

import java.util.List;

/** The slice of map-service's {@code Building} this service needs: its name and the floors it has. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record MapBuildingView(String code, String name, List<Floor> floors) {

    public MapBuildingView {
        floors = floors == null ? List.of() : List.copyOf(floors);
    }

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Floor(String code, String name) {
    }
}
