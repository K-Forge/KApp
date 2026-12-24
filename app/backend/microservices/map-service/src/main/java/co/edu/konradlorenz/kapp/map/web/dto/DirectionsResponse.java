package co.edu.konradlorenz.kapp.map.web.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;

import java.util.List;

/**
 * How to get to a space (map 3.10.0, #300): steps with a {@code kind} and its data, never sentences, and
 * how precisely the space is known.
 *
 * @param walk only between two different buildings that both have a footprint
 */
@Schema(name = "Directions")
@JsonInclude(JsonInclude.Include.NON_NULL)
public record DirectionsResponse(
        Destination destination,
        Precision precision,
        Walk walk,
        List<Step> steps,
        StepFree stepFree
) {

    /** How exactly the space is known, from the most to the least. */
    public enum Precision { ROOM, WING, FLOOR, BUILDING }

    /** Whether the space can be reached without stairs. {@code UNKNOWN} until somebody has checked. */
    public enum StepFree { YES, NO, UNKNOWN }

    public enum Kind { WALK_TO_BUILDING, ENTER, TAKE_VERTICAL, FIND_SPACE }

    /** The floor fields are absent with {@link Precision#BUILDING}. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Destination(String spaceCode, String doorCode, String name, String buildingCode,
                              String buildingName, String floorCode, Double floorLevel, String wing) {
    }

    public record Walk(int metres, int minutes) {
    }

    /** Only the fields of its {@code kind} are set. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Step(Kind kind, String fromBuildingCode, String buildingCode, String address, String floorCode,
                       List<String> entranceSpaceCodes, String fromFloorCode, String toFloorCode,
                       List<Option> options, String spaceCode, String wing) {

        public static Step walkToBuilding(String fromBuildingCode, String buildingCode, String address) {
            return new Step(Kind.WALK_TO_BUILDING, fromBuildingCode, buildingCode, address, null, null, null, null,
                    null, null, null);
        }

        public static Step enter(String buildingCode, String floorCode, List<String> entranceSpaceCodes) {
            return new Step(Kind.ENTER, null, buildingCode, null, floorCode, entranceSpaceCodes, null, null, null,
                    null, null);
        }

        public static Step takeVertical(String fromFloorCode, String toFloorCode, List<Option> options) {
            return new Step(Kind.TAKE_VERTICAL, null, null, null, null, null, fromFloorCode, toFloorCode, options,
                    null, null);
        }

        public static Step findSpace(String spaceCode, String floorCode, String wing) {
            return new Step(Kind.FIND_SPACE, null, null, null, floorCode, null, null, null, null, spaceCode, wing);
        }
    }

    public record Option(String verticalCode, String typeCode, String fromSpaceCode, String toSpaceCode) {
    }
}
