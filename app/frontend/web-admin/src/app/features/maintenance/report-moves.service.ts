import { DestroyRef, Injectable, computed, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { type Observable, Subject } from 'rxjs';
import { AppHttpError } from '../../core/http/api-http-error';
import { t } from '../../core/i18n/i18n.service';
import { waitText } from '../lost-and-found/desk-problem';
import { type DeskProblem, deskProblem } from './maintenance-problem';
import { type Move, offeredMoves, placeText, statusLabel } from './maintenance-format';
import type { MaintenanceReport } from './maintenance.model';
import { MaintenanceService } from './maintenance.service';

/** What a move came to, said for the person, and whether the form it was sent from can stay as it is. */
export interface MoveOutcome {
  id: string;
  /** The report by its category and place, for a notice that is not next to the report. */
  name: string;
  text: string;
  warn: boolean;
  /** The report as it is now, when the move or a second read showed it. */
  report: MaintenanceReport | null;
  /** Nothing is known to have changed and the same move can still be made: the form keeps what was typed. */
  keepForm: boolean;
}

/**
 * Sends the moves of a report and says what they came to. It is not the detail's: the request lives as long as
 * the page does, so closing the detail, opening another row, changing a filter or refreshing does not abort
 * a move that the server may already have made. The answer updates the row (`changes`), and when nobody is
 * looking at the report any more it stays here as a notice for the list to show.
 *
 * <p>One move at a time per report, even if its detail is closed and opened again. When the answer is a `409` or
 * there is none at all (`0`, `500`, `502`, `504`), nothing is repeated on its own: the report is read again and
 * the outcome says where it stands. The reason of a dismissal goes out in one body and is kept nowhere here.
 */
@Injectable({ providedIn: 'root' })
export class ReportMovesService {
  private readonly service = inject(MaintenanceService);
  private readonly destroyRef = inject(DestroyRef);

  private readonly active = signal<ReadonlySet<string>>(new Set());
  private readonly pending = signal<readonly MoveOutcome[]>([]);

  /** The report after a move or a second read, for whoever shows it. */
  readonly changes = new Subject<MaintenanceReport>();
  /** Outcomes nobody has read yet. */
  readonly notices = computed(() => this.pending());

  isBusy(id: string): boolean {
    return this.active().has(id);
  }

  busy(id: string): () => boolean {
    return () => this.active().has(id);
  }

  notice(id: string): MoveOutcome | null {
    return this.pending().find((n) => n.id === id) ?? null;
  }

  acknowledge(id: string): void {
    this.pending.update((all) => all.filter((n) => n.id !== id));
  }

  /** A new visit to the list starts without what the last one left unread; what is still in flight is not touched. */
  forgetNotices(): void {
    this.pending.set([]);
  }

  /** Emits the outcome once, and completes. A move on a report that is already moving sends nothing. */
  run(report: MaintenanceReport, move: Move, own: boolean, reason = ''): Observable<MoveOutcome> {
    const done = new Subject<MoveOutcome>();
    const id = report.id;
    if (this.isBusy(id)) {
      queueMicrotask(() => done.complete());
      return done.asObservable();
    }
    this.acknowledge(id);
    this.active.update((all) => new Set(all).add(id));
    const call =
      move === 'validate'
        ? this.service.validate(id)
        : move === 'start'
          ? this.service.start(id)
          : move === 'resolve'
            ? this.service.resolve(id)
            : this.service.dismiss(id, reason);
    call.pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: (fresh) => {
        this.changes.next(fresh);
        this.finish(done, { id, name: this.nameOf(fresh), text: this.doneText(move, fresh), warn: false, report: fresh, keepForm: false });
      },
      error: (err: unknown) => this.failed(done, report, move, own, deskProblem(err instanceof AppHttpError ? err.apiError : null)),
    });
    return done.asObservable();
  }

  private finish(done: Subject<MoveOutcome>, outcome: MoveOutcome): void {
    this.active.update((all) => {
      const next = new Set(all);
      next.delete(outcome.id);
      return next;
    });
    this.pending.update((all) => [...all.filter((n) => n.id !== outcome.id), outcome]);
    done.next(outcome);
    done.complete();
  }

  private nameOf(report: MaintenanceReport): string {
    return t('Report of {category} in {place}', { category: report.categoryName, place: placeText(report.place) });
  }

  private doneText(move: Move, report: MaintenanceReport): string {
    const state = statusLabel(report.status);
    switch (move) {
      case 'validate':
        return t('Validated. The text is now visible to the community. The state is: {state}.', { state });
      case 'start':
        return t('The work started. The state is: {state}.', { state });
      case 'resolve':
        return t('Resolved. The state is: {state}.', { state });
      case 'dismiss':
        return t('Dismissed. The person who sent it will read the reason. The state is: {state}.', { state });
    }
  }

  private failed(done: Subject<MoveOutcome>, before: MaintenanceReport, move: Move, own: boolean, problem: DeskProblem): void {
    const id = before.id;
    const name = this.nameOf(before);
    const nothing = (text: string) => this.finish(done, { id, name, text, warn: true, report: null, keepForm: true });
    switch (problem.kind) {
      case 'conflict':
        // Not where this page had it (or its own report): read again, and repeat nothing.
        this.readAgain(done, before, move, own, (fresh) =>
          fresh
            ? t('That could not be done: the report is no longer as this page had it, or it is your own. It is now: {state}. Nothing was repeated.', { state: statusLabel(fresh.status) })
            : t('That could not be done: the report is no longer as this page had it, or it is your own. We could not read it again: refresh the list.'),
        );
        return;
      case 'unavailable':
      case 'failed':
      case 'offline':
        // No answer: nothing says it was not done.
        this.readAgain(done, before, move, own, (fresh) => this.unknownText(before, fresh));
        return;
      case 'busy':
        nothing(
          problem.seconds === null
            ? t('The service was busy and nothing was done. Try again in a moment.')
            : t('The service was busy and nothing was done. Try again in {time}.', { time: waitText(problem.seconds) }),
        );
        return;
      case 'forbidden':
        nothing(t('This account may not move the reports of maintenance. Nothing was done.'));
        return;
      case 'notFound':
        nothing(t('That report no longer exists. Nothing was done.'));
        return;
      case 'signedOut':
        nothing(t('Your session ended. Sign in again. Nothing was done.'));
        return;
      case 'throttled':
        nothing(t('Too many requests. Nothing was done. Wait a moment before trying again.'));
        return;
      case 'invalid':
        nothing(`${problem.message} ${t('Nothing was done.')}`);
        return;
      case 'other':
        nothing(`${problem.error.message} ${t('Nothing was done.')}`);
        return;
    }
  }

  private unknownText(before: MaintenanceReport, fresh: MaintenanceReport | null): string {
    if (!fresh) {
      return t('We did not get an answer and could not read the report again, so we do not know if it was done. Refresh the list and check before trying again.');
    }
    const state = statusLabel(fresh.status);
    if (fresh.status === before.status) {
      return t('We did not get an answer. We read the report again: it is still {state}, so it was not done. You can try again.', { state });
    }
    return t('We did not get an answer. We read the report again: it is now {state}. Check that it is what you wanted before doing anything else.', { state });
  }

  /**
   * Reads the report once more and says what that showed. The form stays (with what was typed) only while the
   * same move can still be made: a report that reached a final state, or that the account may not move, closes it.
   */
  private readAgain(done: Subject<MoveOutcome>, before: MaintenanceReport, move: Move, own: boolean, text: (fresh: MaintenanceReport | null) => string): void {
    const settle = (fresh: MaintenanceReport | null) => {
      if (fresh) this.changes.next(fresh);
      const keepForm = fresh === null || offeredMoves(fresh.status, own).includes(move);
      this.finish(done, { id: before.id, name: this.nameOf(fresh ?? before), text: text(fresh), warn: true, report: fresh, keepForm });
    };
    this.service
      .report(before.id)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({ next: (fresh) => settle(fresh), error: () => settle(null) });
  }
}
