package co.edu.konradlorenz.kapp.map.web.dto;

import io.swagger.v3.oas.annotations.media.Schema;

import java.util.List;

/**
 * One stair, lift or ramp of a building, and the space that stands for it on each floor it reaches,
 * the lowest first (#213).
 */
@Schema(name = "VerticalCore")
public record VerticalCoreResponse(String verticalCode, String typeCode, String typeName, List<Stop> floors) {

    /** The space that is this core on one floor. */
    public record Stop(String floorCode, double floorLevel, String spaceCode, String name) {
    }
}
