import mapStyle from '../../../core/design/generated/map-style.json';
import type { Accessibility, Point } from '../buildings/building.model';

/**
 * Mirrors SpaceCategory: the fixed family a type belongs to. Clients draw by category, which is
 * why this list is closed while the types under it are data.
 */
export const SPACE_CATEGORIES = [
  'TEACHING',
  'PUBLIC_SERVICE',
  'OFFICE',
  'SOCIAL',
  'FACILITIES',
  'CIRCULATION',
  'OTHER',
] as const;
export type SpaceCategory = (typeof SPACE_CATEGORIES)[number];

export const CATEGORY_LABELS: Record<SpaceCategory, string> = {
  TEACHING: /* i18n */ 'Teaching',
  PUBLIC_SERVICE: /* i18n */ 'Public service',
  OFFICE: /* i18n */ 'Office',
  SOCIAL: /* i18n */ 'Social and wellbeing',
  FACILITIES: /* i18n */ 'Facilities',
  CIRCULATION: /* i18n */ 'Circulation',
  OTHER: /* i18n */ 'Not identified yet',
};

/**
 * The fill each category is drawn with in the floor editor and the campus map: the light fills of
 * the shared map style, docs/design/map-style.json, which Android and iOS draw with too (#198).
 * scripts/generate-map-style.mjs copies it in at build time. Pale on purpose - a plan should not
 * shout - and the same in both themes, so the label on top always uses a dark ink of its own.
 */
export const CATEGORY_COLORS = Object.fromEntries(
  SPACE_CATEGORIES.map((category) => [category, mapStyle.categories[category].light.toLowerCase()]),
) as Record<SpaceCategory, string>;

/** Mirrors SpaceType: an entry of the catalogue the Space types screen edits. */
export interface SpaceType {
  code: string;
  name: string;
  category: SpaceCategory;
}

/** Mirrors Door: the stretch of a space's outline its door takes up, jamb to jamb. */
export interface Door {
  from: Point;
  to: Point;
}

/** Mirrors Bounds: the rectangle around a shape. */
export interface Bounds {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * Mirrors Space in docs/api/map.openapi.yaml.
 *
 * Two codes, kept apart on purpose: `code` identifies the space and is never shown; `doorCode`
 * is what is printed on the door, and is absent when nothing is. A generated code on screen
 * looks exactly like a real one.
 */
export interface Space {
  id: string;
  code: string;
  doorCode?: string | null;
  baseCode?: string | null;
  wing?: string | null;
  name: string;
  typeCode: string;
  typeName?: string;
  category?: SpaceCategory;
  buildingId: string;
  buildingCode: string;
  campus: string;
  floorCode: string;
  floorLevel: number;
  aliases: string[];
  /** Corners of its outline on the floor, in order. Absent while it is only inventoried. */
  shape?: Point[] | null;
  /** The rectangle around the shape. Absent with it. */
  bounds?: Bounds | null;
  /** Its ways in, each on the shape's outline. */
  doors?: Door[];
  accessVia?: string | null;
  /** The space's own value; absent when it takes the floor's. */
  accessibility?: Accessibility | null;
  effectiveAccessibility: Accessibility;
  note?: string | null;
  capacity?: number;
  /** The stair, lift or ramp this is on every floor it reaches. Only on a CIRCULATION type. */
  verticalCode?: string | null;
}

/** Mirrors SpaceRequest - the create/update payload. */
export interface SpaceRequest {
  code: string;
  doorCode?: string | null;
  wing?: string | null;
  name: string;
  typeCode: string;
  buildingCode: string;
  floorCode: string;
  aliases: string[];
  shape?: Point[] | null;
  doors?: Door[];
  accessVia?: string | null;
  accessibility?: Accessibility | null;
  note?: string | null;
  capacity?: number;
  /** Absent or empty unties it; a save that leaves it out takes it away. */
  verticalCode?: string | null;
}

export interface SpaceSearchFilters {
  /** Omit to list rather than search: the server lists by the other filters. */
  q?: string;
  page: number;
  size: number;
  campus?: string;
  type?: string;
  category?: SpaceCategory;
  buildingCode?: string;
  wing?: string;
  floor?: string;
}

/** What to put on screen for a space: its door code, or nothing - never its internal code. */
export function shownCode(space: Pick<Space, 'doorCode'>): string | null {
  return space.doorCode ?? null;
}
