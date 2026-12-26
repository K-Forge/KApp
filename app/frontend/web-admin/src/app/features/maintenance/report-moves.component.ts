import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, computed, inject, input, output, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskProblem } from './maintenance-problem';
import { type Move, REASON_MAX, REASON_MIN, offeredMoves, reasonProblem, statusLabel, tidyReason } from './maintenance-format';
import type { MaintenanceReport } from './maintenance.model';
import { MaintenanceService } from './maintenance.service';
import { waitText } from '../lost-and-found/desk-problem';

/**
 * The moves a report can make, and only the ones its state allows: validate, start, resolve and dismiss.
 *
 * <p>Validating, resolving and dismissing ask first, because none of them comes back; starting does not.
 * One request at a time. When the answer is a `409`, or there is no answer at all (`0`, `500`, `502`,
 * `504`), nothing is repeated on its own: the report is read again and the screen says where it stands.
 * The reason of a dismissal is typed here, goes out in one body and is never in the console, the address
 * or the browser's storage; if the request fails it stays in the box.
 */
@Component({
  selector: 'app-report-moves',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="moves stack" role="group" aria-labelledby="moves-title">
      <h3 id="moves-title">{{ 'What to do with this report' | t }}</h3>

      @if (result(); as r) {
        <p #resultBox class="result" [class.warn]="r.warn" role="status" tabindex="-1" id="move-result">{{ r.text }}</p>
      }

      @if (own() && ownBlocked()) {
        <p class="text-muted">{{ 'You sent this report, so you cannot validate or dismiss it. Another person from maintenance has to.' | t }}</p>
      }

      @if (step(); as current) {
        @if (current === 'dismiss') {
          <form class="stack" (submit)="submitDismiss($event)" novalidate>
            <label for="dismiss-reason">{{ 'Why it is dismissed' | t }}</label>
            <p id="dismiss-help" class="text-muted">{{ 'The person who sent the report reads this. Say what they can do, for example to send it again without a name. It cannot be undone.' | t }}</p>
            <textarea
              #reasonBox
              id="dismiss-reason"
              rows="4"
              [value]="reason()"
              [attr.maxlength]="null"
              [attr.aria-invalid]="shownProblem() ? 'true' : null"
              [attr.aria-describedby]="shownProblem() ? 'dismiss-help dismiss-count dismiss-error' : 'dismiss-help dismiss-count'"
              (input)="onReason($event)"
            ></textarea>
            <p id="dismiss-count" class="text-muted small">{{ length() }} / {{ max }}</p>
            @if (shownProblem(); as text) {
              <p id="dismiss-error" class="problem" role="alert">{{ text }}</p>
            }
            @if (failure(); as text) {
              <p class="problem" role="alert">{{ text }}</p>
            }
            <div class="actions">
              <button type="submit" class="btn btn-danger" [attr.aria-disabled]="busy()">{{ busy() ? ('Dismissing…' | t) : ('Dismiss the report' | t) }}</button>
              <button type="button" class="btn" [attr.aria-disabled]="busy()" (click)="cancel()">{{ 'Cancel' | t }}</button>
            </div>
          </form>
        } @else {
          <div class="stack" role="group" aria-labelledby="confirm-text">
            <p id="confirm-text" #confirmBox tabindex="-1">{{ question(current) }}</p>
            @if (current === 'validate') {
              <p class="text-muted">{{ 'Once validated, the text is visible to the whole community. Check that it does not name anybody.' | t }}</p>
            }
            @if (failure(); as text) {
              <p class="problem" role="alert">{{ text }}</p>
            }
            <div class="actions">
              <button type="button" class="btn btn-primary" [attr.aria-disabled]="busy()" (click)="run(current)">{{ busy() ? ('Working…' | t) : confirmLabel(current) }}</button>
              <button type="button" class="btn" [attr.aria-disabled]="busy()" (click)="cancel()">{{ 'Cancel' | t }}</button>
            </div>
          </div>
        }
      } @else if (moves().length > 0) {
        <div class="actions">
          @for (move of moves(); track move) {
            <button
              type="button"
              class="btn"
              [class.btn-primary]="move === 'validate' || move === 'start'"
              [id]="'move-' + move"
              [attr.aria-disabled]="busy()"
              (click)="choose(move)"
            >
              {{ moveLabel(move) }}
            </button>
          }
        </div>
        @if (moves().includes('validate')) {
          <p class="text-muted">{{ 'Validating makes the text visible to the whole community. Read it first: if it names a person, dismiss it instead.' | t }}</p>
        }
      } @else {
        <p class="text-muted">{{ 'There is nothing left to do with a report in this state.' | t }}</p>
      }
    </div>
  `,
  styles: `
    h3,
    p {
      margin: 0;
    }
    textarea {
      width: 100%;
      resize: vertical;
    }
    .result {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--border);
      border-radius: 0.5rem;
    }
    .result.warn,
    .problem {
      border: 1px solid var(--danger);
      border-radius: 0.5rem;
      padding: 0.5rem 0.75rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
    }
    .small {
      font-size: 0.8rem;
    }
  `,
})
export class ReportMovesComponent {
  private readonly service = inject(MaintenanceService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);
  private readonly resultBox = viewChild<ElementRef<HTMLElement>>('resultBox');
  private readonly reasonBox = viewChild<ElementRef<HTMLTextAreaElement>>('reasonBox');
  private readonly confirmBox = viewChild<ElementRef<HTMLElement>>('confirmBox');

  readonly report = input.required<MaintenanceReport>();
  /** Whether the report is the signed-in account's own. */
  readonly own = input(false);
  /** The report as it is now: after a move, or after reading it again. */
  readonly changed = output<MaintenanceReport>();

  readonly max = REASON_MAX;
  readonly moves = computed(() => offeredMoves(this.report().status, this.own()));
  /** There is a move this account would have if the report were somebody else's. */
  readonly ownBlocked = computed(() => offeredMoves(this.report().status, false).length > this.moves().length);
  readonly step = signal<Move | null>(null);
  readonly busy = signal(false);
  readonly reason = signal('');
  readonly touched = signal(false);
  readonly failure = signal<string | null>(null);
  readonly result = signal<{ text: string; warn: boolean } | null>(null);
  readonly length = computed(() => tidyReason(this.reason()).length);
  readonly shownProblem = computed(() => {
    if (!this.touched()) return null;
    const problem = reasonProblem(this.reason());
    if (problem === 'short') return t('Write at least {n} characters.', { n: REASON_MIN });
    return problem === 'long' ? t('Write at most {n} characters.', { n: REASON_MAX }) : null;
  });

  moveLabel(move: Move): string {
    switch (move) {
      case 'validate':
        return t('Validate');
      case 'start':
        return t('Start the work');
      case 'resolve':
        return t('Mark as resolved');
      case 'dismiss':
        return t('Dismiss this report');
    }
  }

  question(move: Move): string {
    switch (move) {
      case 'validate':
        return t('Validate this report? It cannot be undone.');
      case 'resolve':
        return t('Mark this report as resolved? It cannot be undone.');
      default:
        return '';
    }
  }

  confirmLabel(move: Move): string {
    return move === 'validate' ? t('Yes, validate') : t('Yes, it is resolved');
  }

  choose(move: Move): void {
    if (this.busy()) return;
    this.result.set(null);
    this.failure.set(null);
    if (move === 'start') {
      this.run('start');
      return;
    }
    this.step.set(move);
    setTimeout(() => (move === 'dismiss' ? this.reasonBox() : this.confirmBox())?.nativeElement.focus());
  }

  cancel(): void {
    if (this.busy()) return;
    const move = this.step();
    this.step.set(null);
    this.failure.set(null);
    this.touched.set(false);
    // The reason is not kept once the person gives up.
    this.reason.set('');
    setTimeout(() => this.host.nativeElement.querySelector<HTMLElement>(`#move-${move}`)?.focus());
  }

  onReason(event: Event): void {
    this.reason.set((event.target as HTMLTextAreaElement).value);
  }

  submitDismiss(event: Event): void {
    event.preventDefault();
    this.touched.set(true);
    if (this.busy() || reasonProblem(this.reason()) !== null) return;
    this.run('dismiss');
  }

  /** One request at a time: a second click while one is out sends nothing. */
  run(move: Move): void {
    if (this.busy()) return;
    const before = this.report();
    const id = before.id;
    this.busy.set(true);
    this.failure.set(null);
    const call =
      move === 'validate'
        ? this.service.validate(id)
        : move === 'start'
          ? this.service.start(id)
          : move === 'resolve'
            ? this.service.resolve(id)
            : this.service.dismiss(id, this.reason());
    call.pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: (report) => {
        this.busy.set(false);
        this.step.set(null);
        this.reason.set('');
        this.touched.set(false);
        this.changed.emit(report);
        this.say(this.doneText(move, report), false);
      },
      error: (err: unknown) => this.failed(move, before, deskProblem(err instanceof AppHttpError ? err.apiError : null)),
    });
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

  private failed(move: Move, before: MaintenanceReport, problem: DeskProblem): void {
    switch (problem.kind) {
      case 'conflict':
        // Not where this page had it (or its own report): read again, and repeat nothing.
        this.readAgain(before, (fresh) =>
          fresh
            ? t('That could not be done: the report is no longer as this page had it, or it is your own. It is now: {state}. Nothing was repeated.', { state: statusLabel(fresh.status) })
            : t('That could not be done: the report is no longer as this page had it, or it is your own. We could not read it again: refresh the list.'),
        );
        return;
      case 'unavailable':
      case 'failed':
      case 'offline':
        // No answer: nothing says it was not done.
        this.readAgain(before, (fresh) => this.unknownText(before, fresh));
        return;
      case 'busy':
        this.stay(
          problem.seconds === null
            ? t('The service was busy and nothing was done. Try again in a moment.')
            : t('The service was busy and nothing was done. Try again in {time}.', { time: waitText(problem.seconds) }),
        );
        return;
      case 'forbidden':
        this.stay(t('This account may not move the reports of maintenance. Nothing was done.'));
        return;
      case 'notFound':
        this.stay(t('That report no longer exists. Nothing was done.'));
        return;
      case 'signedOut':
        this.stay(t('Your session ended. Sign in again. Nothing was done.'));
        return;
      case 'throttled':
        this.stay(t('Too many requests. Nothing was done. Wait a moment before trying again.'));
        return;
      case 'invalid':
        this.stay(`${problem.message} ${t('Nothing was done.')}`);
        return;
      case 'other':
        this.stay(`${problem.error.message} ${t('Nothing was done.')}`);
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

  /** Reads the report again for the screen and says what that showed; the form is closed, since the move is not repeated. */
  private readAgain(before: MaintenanceReport, text: (fresh: MaintenanceReport | null) => string): void {
    this.service
      .report(before.id)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (fresh) => this.settle(fresh, text(fresh)),
        error: () => this.settle(null, text(null)),
      });
  }

  private settle(fresh: MaintenanceReport | null, text: string): void {
    this.busy.set(false);
    this.step.set(null);
    this.reason.set('');
    this.touched.set(false);
    if (fresh) this.changed.emit(fresh);
    this.say(text, true);
  }

  /** A refusal with nothing done: the form stays open with what was typed, and the reason is not lost. */
  private stay(text: string): void {
    this.busy.set(false);
    if (this.step() === null) this.say(text, true);
    else this.failure.set(text);
  }

  private say(text: string, warn: boolean): void {
    this.result.set({ text, warn });
    setTimeout(() => this.resultBox()?.nativeElement.focus());
  }
}
