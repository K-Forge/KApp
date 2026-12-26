import { t } from '../../core/i18n/i18n.service';
import type { MapSpace, ReportPlace } from './maintenance.model';

/** The building, floor and space by their names, as far as the report was placed. */
export function placeText(place: ReportPlace): string {
  return [place.buildingName, place.floorName, place.spaceName].filter((part): part is string => !!part).join(' · ');
}

const STATUS_LABELS: Record<string, string> = {
  REPORTED: /* i18n */ 'Waiting for validation',
  VALIDATED: /* i18n */ 'Validated',
  IN_PROGRESS: /* i18n */ 'In progress',
  RESOLVED: /* i18n */ 'Resolved',
  DISMISSED: /* i18n */ 'Dismissed',
  WITHDRAWN: /* i18n */ 'Withdrawn',
};

/** An unknown state is shown as it arrives: the contract adds values without a new version. */
export function statusLabel(status: string): string {
  return STATUS_LABELS[status] ? t(STATUS_LABELS[status]) : status;
}

/** Says which way the list runs: the queue to validate is the one that goes oldest first. */
export function orderText(status: string | undefined): string {
  return status === 'REPORTED' ? t('Oldest first: the one that has waited longest is at the top.') : t('Newest first.');
}

/**
 * The text of each option of the space filter. Names repeat (a floor can have a dozen "Sin identificar"),
 * and twelve identical options cannot be told apart: the door code is added when the name does not already
 * hold it, and for a name that still repeats, the space's code.
 */
export function spaceOptions(spaces: MapSpace[]): { code: string; text: string }[] {
  const withDoor = spaces.map((space) => {
    const door = space.doorCode?.trim();
    return { space, text: door && !space.name.includes(door) ? `${space.name} (${door})` : space.name };
  });
  const seen = new Map<string, number>();
  for (const { text } of withDoor) seen.set(text, (seen.get(text) ?? 0) + 1);
  return withDoor.map(({ space, text }) => ({
    code: space.code,
    text: (seen.get(text) ?? 0) > 1 && !text.includes(space.code) ? `${text} (${space.code})` : text,
  }));
}

export type Move = 'validate' | 'start' | 'resolve' | 'dismiss';

/** The contract's size for a dismissal reason. */
export const REASON_MIN = 10;
export const REASON_MAX = 300;

/**
 * What the contract lets each state do. `VALIDATED` may go straight to `RESOLVED`; the final states and any
 * state this screen does not know offer nothing. The server decides in the end: this is only what is offered.
 */
export function movesFor(status: string): Move[] {
  switch (status) {
    case 'REPORTED':
      return ['validate', 'dismiss'];
    case 'VALIDATED':
      return ['start', 'resolve', 'dismiss'];
    case 'IN_PROGRESS':
      return ['resolve', 'dismiss'];
    default:
      return [];
  }
}

/** Maintenance cannot validate or dismiss its own report; the server says `409`. */
export function offeredMoves(status: string, own: boolean): Move[] {
  return movesFor(status).filter((move) => !(own && (move === 'validate' || move === 'dismiss')));
}

/** What the server does to a reason before it counts it: line breaks and tabs become spaces, then the ends are cut. */
export function tidyReason(raw: string): string {
  return raw.replace(/\r\n/g, ' ').replace(/\n/g, ' ').replace(/\t/g, ' ').trim();
}

export function reasonProblem(raw: string): 'short' | 'long' | null {
  const length = tidyReason(raw).length;
  return length < REASON_MIN ? 'short' : length > REASON_MAX ? 'long' : null;
}

const EVENT_LABELS: Record<string, string> = {
  REPORTED: /* i18n */ 'Reported',
  VALIDATED: /* i18n */ 'Validated by maintenance',
  STARTED: /* i18n */ 'Work started',
  RESOLVED: /* i18n */ 'Resolved',
  DISMISSED: /* i18n */ 'Dismissed',
  WITHDRAWN: /* i18n */ 'Withdrawn by its author',
};

/** What happened, in words; a type the screen does not know is shown as it came. */
export function eventLabel(type: string): string {
  return EVENT_LABELS[type] ? t(EVENT_LABELS[type]) : type;
}

/**
 * Who did it. The contract names an account by its id only, and the id is not shown nor looked up in another
 * service: the person in session, the report's author, or somebody else from maintenance.
 */
export function actorText(actorId: string, ownId: string | null, authorId: string): string {
  if (ownId !== null && actorId === ownId) return t('You');
  if (actorId === authorId) return t('Whoever sent the report');
  return t('Another person from maintenance');
}
