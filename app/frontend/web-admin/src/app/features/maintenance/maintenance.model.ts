/**
 * Mirrors the maintenance half of docs/api/damage-reports.openapi.yaml (1.0.0).
 *
 * <p>The text and the e-mail are for the screen only: they are never put in a URL, a log, a toast that
 * stays or the browser's storage. An unknown state or category is not an error (the contract adds
 * values without a new version), so these are open strings and the screen shows what arrives.
 */
export type ReportStatus = 'REPORTED' | 'VALIDATED' | 'IN_PROGRESS' | 'RESOLVED' | 'DISMISSED' | 'WITHDRAWN';

export const REPORT_STATUSES: ReportStatus[] = ['REPORTED', 'VALIDATED', 'IN_PROGRESS', 'RESOLVED', 'DISMISSED', 'WITHDRAWN'];

export interface DamageCategory {
  code: string;
  name: string;
}

export interface ReportPlace {
  buildingCode: string;
  buildingName: string;
  floorCode?: string | null;
  floorName?: string | null;
  spaceCode?: string | null;
  spaceName?: string | null;
}

/** A report as maintenance sees it: the text, who sent it and, for a dismissed one, why. */
export interface MaintenanceReport {
  id: string;
  status: ReportStatus | string;
  categoryCode: string;
  categoryName: string;
  place: ReportPlace;
  reportedOn: string;
  reportedAt: string;
  statusChangedAt: string;
  affectedCount: number;
  description: string;
  dismissalReason: string | null;
  reportedById: string;
  reportedByEmail: string;
}

export interface Page<T> {
  items: T[];
  /** Opaque: sent back exactly as it came, never built. Null on the last page. */
  nextCursor: string | null;
}

/** What the map says about the places a filter can name. Names come from the map, never from the code. */
export interface MapFloor {
  code: string;
  name: string;
}

export interface MapBuilding {
  code: string;
  name: string;
  floors: MapFloor[];
}

export interface MapSpace {
  code: string;
  name: string;
  /** What is printed on the door; absent when the door has nothing on it. */
  doorCode?: string | null;
}

export interface QueueFilter {
  status?: ReportStatus;
  categoryCode?: string;
  buildingCode?: string;
  floorCode?: string;
  spaceCode?: string;
}

/** One thing that happened to a report. The contract gives the account's id and no name, and so does the screen. */
export interface HistoryEvent {
  id: string;
  /** Open on purpose: a type the screen does not know is shown as it arrives. */
  type: string;
  at: string;
  actorId: string;
  fromStatus: string | null;
  toStatus: string;
  reason: string | null;
}

export interface ReportHistory {
  reportId: string;
  events: HistoryEvent[];
}
