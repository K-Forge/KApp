package co.edu.konradlorenz.kapp.lostandfound.place;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** The slice of map-service's {@code Space} this service needs: its name and where it is. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record MapSpaceView(String code, String name, String buildingCode, String floorCode) {
}
