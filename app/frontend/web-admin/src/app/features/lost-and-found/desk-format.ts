import { t } from '../../core/i18n/i18n.service';
import type { HistoryEvent, Place } from './lost-and-found.model';

/** The building, floor and space by their names, as far as the object was placed. */
export function placeText(place: Place): string {
  return [place.buildingName, place.floorName, place.spaceName].filter((part): part is string => !!part).join(' · ');
}

/** The first eight characters of an id: enough to tell two apart on a screen, never the whole account. */
export function shortId(id: string): string {
  return id.slice(0, 8);
}

/** A code in two groups of four, `K7QM 2XRP`: it is read out loud, and eight in a row are lost. */
export function codeGroups(code: string): [string, string] {
  return [code.slice(0, 4), code.slice(4)];
}

const STATUS_LABELS: Record<string, string> = {
  IN_STORAGE: /* i18n */ 'In storage',
  RESERVED: /* i18n */ 'Reserved',
  DELIVERED: /* i18n */ 'Delivered',
  PENDING: /* i18n */ 'Waiting',
  CONFIRMED: /* i18n */ 'Confirmed',
  REJECTED: /* i18n */ 'Rejected',
  CANCELLED: /* i18n */ 'Cancelled',
  COMPLETED: /* i18n */ 'Completed',
};

/** An unknown status is shown as it arrives: the contract adds values without a new version. */
export function statusLabel(status: string): string {
  return STATUS_LABELS[status] ? t(STATUS_LABELS[status]) : status;
}

const EVENT_LABELS: Record<string, string> = {
  HANDED_IN: /* i18n */ 'Handed in to Reception',
  CLAIM_SUBMITTED: /* i18n */ 'Claim sent',
  CLAIM_CONFIRMED: /* i18n */ 'Claim confirmed',
  CLAIM_REJECTED: /* i18n */ 'Claim rejected',
  CLAIM_CANCELLED: /* i18n */ 'Claim cancelled',
  CLAIM_RELEASED: /* i18n */ 'Claim released',
  DELIVERY_CODE_ISSUED: /* i18n */ 'Delivery code issued',
  DELIVERED: /* i18n */ 'Delivered',
};

export function eventLabel(type: string): string {
  return EVENT_LABELS[type] ? t(EVENT_LABELS[type]) : type;
}

/**
 * Who did it, only as far as the kind of event says. A hand-in may be filed by the finder or by
 * Reception for somebody with no account, and a cancellation by the owner or by a delivery to
 * somebody else: for those the screen gives the account's short id and does not guess.
 */
export function actorText(event: Pick<HistoryEvent, 'type' | 'actorId'>): string {
  const account = t('account {id}', { id: shortId(event.actorId) });
  switch (event.type) {
    case 'CLAIM_CONFIRMED':
    case 'CLAIM_REJECTED':
    case 'CLAIM_RELEASED':
    case 'DELIVERED':
      return `${t('Reception')} · ${account}`;
    case 'CLAIM_SUBMITTED':
    case 'DELIVERY_CODE_ISSUED':
      return `${t('The claimant')} · ${account}`;
    default:
      return account;
  }
}
