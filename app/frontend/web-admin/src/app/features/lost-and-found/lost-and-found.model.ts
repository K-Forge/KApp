/**
 * Mirrors the Reception half of docs/api/lost-and-found.openapi.yaml (1.0.3).
 *
 * <p>Descriptions and e-mails are for the desk's screen only: they are never put in a URL, a log,
 * a toast that stays or the browser's storage. An unknown status, category or event type is not an
 * error: the contract adds values without a new version, so these are open strings and the screen
 * shows what arrives.
 */
export type ItemStatus = 'IN_STORAGE' | 'RESERVED' | 'DELIVERED';
export type ClaimStatus = 'PENDING' | 'CONFIRMED' | 'REJECTED' | 'CANCELLED' | 'COMPLETED';

export interface Category {
  code: string;
  name: string;
  photoAllowed: boolean;
}

export interface Place {
  buildingCode: string;
  buildingName: string;
  floorCode?: string | null;
  floorName?: string | null;
  spaceCode?: string | null;
  spaceName?: string | null;
}

/** What the desk sees of an object: the finder's description and e-mail included. */
export interface ReceptionItem {
  id: string;
  status: ItemStatus | string;
  categoryCode: string;
  categoryName: string;
  description: string;
  place: Place;
  foundAt: string;
  handedInBy: string;
  handedInByEmail: string;
  handedInAt: string;
  pendingClaims: number;
}

export interface ReceptionClaim {
  id: string;
  status: ClaimStatus | string;
  claimDescription: string;
  claimantId: string;
  claimantEmail: string;
  item: ReceptionItem;
  rejectionReason: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface Page<T> {
  items: T[];
  /** Opaque: sent back exactly as it came, never built. Null on the last page. */
  nextCursor: string | null;
}

/** The one place the code is ever held: the answer that creates it. */
export interface HandInCode {
  code: string;
  expiresAt: string;
}

export interface Delivery {
  message: string;
  claimId: string;
  claimantEmail: string;
  item: ReceptionItem;
  deliveredAt: string;
}

export interface HistoryEvent {
  id: string;
  type: string;
  at: string;
  actorId: string;
  claimId: string | null;
  reason: string | null;
}

export interface ItemHistory {
  itemId: string;
  events: HistoryEvent[];
}

/** The reason Reception writes when it rejects or releases a claim: 5 to 300 characters once trimmed. */
export const REASON_MIN = 5;
export const REASON_MAX = 300;

export function reasonProblem(reason: string): 'short' | 'long' | null {
  const length = reason.trim().length;
  return length < REASON_MIN ? 'short' : length > REASON_MAX ? 'long' : null;
}
