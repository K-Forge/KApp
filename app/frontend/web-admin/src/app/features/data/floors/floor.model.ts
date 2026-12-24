import type { Accessibility, Compass, Corridor, FloorStatus, Point, Wing } from '../buildings/building.model';
import type { Door, Space } from '../spaces/space.model';

/**
 * Mirrors FloorDetail in docs/api/map.openapi.yaml: one floor with every space on it, placed or
 * not, and the version a layout save has to send back.
 */
export interface FloorDetail {
  code: string;
  level: number;
  name: string;
  status: FloorStatus;
  accessibility: Accessibility;
  note?: string | null;
  width: number;
  height: number;
  top?: Compass | null;
  outline?: Point[];
  corridors?: Corridor[];
  version: number;
  buildingId: string;
  buildingCode: string;
  buildingName: string;
  campus: string;
  wings?: Wing[];
  spaces: Space[];
}

/** Mirrors VerticalCore: one stair, lift or ramp of a building and the floors it reaches, lowest first. */
export interface VerticalCore {
  verticalCode: string;
  typeCode: string;
  typeName?: string;
  floors: { floorCode: string; floorLevel: number; spaceCode: string; name?: string }[];
}

/** Mirrors LayoutSpace: a SpaceRequest minus the building and the floor, which the path names. */
export interface LayoutSpace {
  code: string;
  doorCode?: string | null;
  wing?: string | null;
  name: string;
  typeCode: string;
  aliases: string[];
  /** Corners of its outline, in order; absent for a space known to be here but not drawn yet. */
  shape?: Point[] | null;
  doors: Door[];
  accessVia?: string | null;
  accessibility?: Accessibility | null;
  note?: string | null;
  capacity?: number | null;
  /**
   * The stair, lift or ramp this space is on every floor it reaches. A layout save replaces the
   * whole floor, so a space that does not send it loses it. Optional only so that a draft kept on
   * a device before the field existed still reads.
   */
  verticalCode?: string | null;
}

/** Mirrors FloorLayoutRequest: the whole floor at once, refused with 409 if `version` is stale. */
export interface FloorLayoutRequest {
  version: number;
  width: number;
  height: number;
  /** Null keeps the floor's. */
  top: Compass | null;
  outline: Point[];
  status: FloorStatus;
  accessibility: Accessibility;
  note?: string | null;
  corridors: Corridor[];
  spaces: LayoutSpace[];
}
