import { t } from '../../core/i18n/i18n.service';
import { type DeskProblem, waitText } from '../lost-and-found/desk-problem';

export { deskProblem } from '../lost-and-found/desk-problem';
export type { DeskProblem };

/**
 * What a read that did not work says, for this desk. The classification of the answer (off, failed,
 * offline, refused...) is the Reception desk's `deskProblem`; only the words are this desk's.
 */
export function maintenanceMessage(problem: DeskProblem): string {
  switch (problem.kind) {
    case 'unavailable':
      return t('The damage reports service is off, so nobody can tell what has been reported. This is not an empty queue.');
    case 'failed':
      return t('We could not read the reports. Try again; if it keeps failing, tell the person who looks after the portal.');
    case 'offline':
      return t('This computer could not reach the server. Check the connection and try again.');
    case 'busy':
      return problem.seconds === null
        ? t('The service is busy. Try again in a moment.')
        : t('The service is busy. Try again in {time}.', { time: waitText(problem.seconds) });
    case 'forbidden':
      return t('This account may not read the reports of maintenance.');
    case 'invalid':
      return problem.message;
    case 'notFound':
      return t('That report no longer exists.');
    case 'signedOut':
      return t('Your session ended. Sign in again.');
    case 'throttled':
      return t('Too many requests. Wait a moment before trying again.');
    case 'conflict':
      return t('That could not be read right now. Try again.');
    case 'other':
      return problem.error.message;
  }
}
