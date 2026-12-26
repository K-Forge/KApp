import { t } from '../../core/i18n/i18n.service';
import type { ReportPlace } from './maintenance.model';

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
