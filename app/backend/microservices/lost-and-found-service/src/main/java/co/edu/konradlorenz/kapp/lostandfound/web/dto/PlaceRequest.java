package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record PlaceRequest(
        @NotBlank @Size(max = 20) String buildingCode,
        @Size(max = 20) String floorCode,
        @Size(max = 40) String spaceCode) {
}
