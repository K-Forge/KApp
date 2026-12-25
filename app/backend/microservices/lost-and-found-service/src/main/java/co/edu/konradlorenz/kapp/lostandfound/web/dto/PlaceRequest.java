package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record PlaceRequest(
        @NotBlank @Size(max = 20) @Pattern(regexp = CODE, message = "letters, digits and dashes only") String buildingCode,
        @Size(max = 20) @Pattern(regexp = "^$|" + CODE, message = "letters, digits and dashes only") String floorCode,
        @Size(max = 40) @Pattern(regexp = "^$|" + CODE, message = "letters, digits and dashes only") String spaceCode) {

    /**
     * What a code of the map looks like (the map's own rule). Anything else, a slash above all, never reaches
     * map-service: the code goes into the path of the request, and a {@code /} or {@code ..} would change which
     * resource is asked for.
     */
    static final String CODE = "^[A-Za-z0-9][A-Za-z0-9-]*$";
}
