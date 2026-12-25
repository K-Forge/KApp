import type { ApiError } from '../../core/http/api-error.model';
import { t } from '../../core/i18n/i18n.service';

/**
 * What went wrong at the desk, said the way the person standing there needs it, and nothing more
 * than the server told us.
 *
 * <p>Two of these cover several cases on purpose, and the screen must not pick one:
 * <ul>
 *   <li>`409`: the claim is not in that state any more, the object already has a confirmed claim,
 *       or it is the caller's own claim. The screen reads the list again and says so.</li>
 *   <li>`403`: no permission, or (on a delivery) a code that is wrong, expired or already used.
 *       Those three are one body by design.</li>
 * </ul>
 */
export type DeskProblem =
  /** The service is not there: the gateway has nothing to send the request to, or it did not answer in time. */
  | { kind: 'unavailable' }
  /** The service answered with a failure of its own (500). Reading again may work. */
  | { kind: 'failed' }
  /** The request did not reach anybody: the person's own connection, or a wrong address. */
  | { kind: 'offline' }
  /** Too many requests on one code: `seconds` is what `Retry-After` said, or null when the browser could not read it. */
  | { kind: 'throttled'; seconds: number | null }
  /** Two requests collided on one code (or the map could not confirm): nothing was spent. */
  | { kind: 'busy'; seconds: number | null }
  | { kind: 'conflict' }
  | { kind: 'forbidden' }
  | { kind: 'invalid'; message: string }
  | { kind: 'notFound' }
  | { kind: 'signedOut' }
  | { kind: 'other'; error: ApiError };

/** The words the gateway's own 503 carries when no service is behind a route (ServiceUnavailableHandler). */
const GATEWAY_UNAVAILABLE = 'This part of KApp is not available right now';

export function deskProblem(error: ApiError | null | undefined): DeskProblem {
  if (!error) return { kind: 'failed' };
  const seconds = error.retryAfterSeconds ?? null;
  switch (error.status) {
    case 0:
      return { kind: 'offline' };
    case 400:
    case 422:
      return { kind: 'invalid', message: error.message };
    case 401:
      return { kind: 'signedOut' };
    case 403:
      return { kind: 'forbidden' };
    case 404:
      return { kind: 'notFound' };
    case 409:
      return { kind: 'conflict' };
    case 429:
      return { kind: 'throttled', seconds };
    case 500:
      return { kind: 'failed' };
    case 502:
    case 504:
      return { kind: 'unavailable' };
    case 503:
      // The service's own "busy" carries Retry-After; the gateway's "nothing there" does not. When
      // the browser may not read headers (another origin without Access-Control-Expose-Headers)
      // the gateway's fixed words say which it was.
      return seconds !== null || !error.message.startsWith(GATEWAY_UNAVAILABLE) ? { kind: 'busy', seconds } : { kind: 'unavailable' };
    default:
      return error.status >= 500 ? { kind: 'failed' } : { kind: 'other', error };
  }
}

/** `3 minutes 20 seconds`, `45 seconds`: what is left, for a person waiting. */
export function waitText(seconds: number): string {
  const total = Math.max(1, Math.ceil(seconds));
  const minutes = Math.floor(total / 60);
  const rest = total % 60;
  if (minutes === 0) return t('{n} s', { n: rest });
  return rest === 0 ? t('{m} min', { m: minutes }) : t('{m} min {n} s', { m: minutes, n: rest });
}

/** What the screen says, by what the person was doing. `delivery` is the one with a code in it. */
export function deskMessage(problem: DeskProblem, doing: 'read' | 'write' | 'delivery' = 'write'): string {
  switch (problem.kind) {
    case 'unavailable':
      return doing === 'read'
        ? t('The service is off, so nobody can tell what is in storage. This is not an empty list.')
        : t('That could not be done: lost and found is not available right now. Try again in a moment.');
    case 'failed':
      return doing === 'read'
        ? t('We could not read it. Try again; if it keeps failing, tell the person who looks after the portal.')
        : t('That could not be done. You can try again; if it keeps failing, tell the person who looks after the portal.');
    case 'offline':
      return t('This computer could not reach the server. Check the connection and try again.');
    case 'throttled':
      return problem.seconds === null
        ? t('Too many wrong codes. This desk is locked for a few minutes, even for a right code. Wait before trying again.')
        : t('Too many wrong codes. This desk is locked, even for a right code. Wait {time} before trying again.', { time: waitText(problem.seconds) });
    case 'busy':
      if (doing !== 'delivery') {
        return problem.seconds === null
          ? t('The service is busy. Try again in a moment.')
          : t('The service is busy. Try again in {time}.', { time: waitText(problem.seconds) });
      }
      return problem.seconds === null
        ? t('The service is busy. Nothing was spent. Try again in a moment.')
        : t('The service is busy. Nothing was spent. Try again in {time}.', { time: waitText(problem.seconds) });
    case 'conflict':
      return t('Nothing was changed: somebody else already decided this, the object already has a confirmed claim, or it is your own claim. We read the list again: check it before going on.');
    case 'forbidden':
      return doing === 'delivery'
        ? t('The code is not valid, or this account may not close deliveries. Ask the person to show the code again.')
        : t('This account may not do that.');
    case 'invalid':
      return doing === 'delivery' ? t('That is not a code: it has eight letters and numbers. Nothing was spent.') : problem.message;
    case 'notFound':
      return t('That no longer exists. We read the list again.');
    case 'signedOut':
      return t('Your session ended. Sign in again.');
    case 'other':
      return problem.error.message;
  }
}

/**
 * Whether the answer to a write never came, so nobody knows whether it was applied: no network, a
 * failure of the service, a service that is not there, or a busy one. The screen then reads the
 * state again before it says anything or offers to repeat.
 */
export function outcomeUnknown(problem: DeskProblem): boolean {
  return ['offline', 'failed', 'unavailable', 'busy'].includes(problem.kind);
}

/** Whether the screen should show the page's "not available" state instead of the work. */
export function isUnavailable(problem: DeskProblem): boolean {
  return problem.kind === 'unavailable';
}
