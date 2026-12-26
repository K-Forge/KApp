import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, computed, effect, untracked, inject, input, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type Move, REASON_MAX, REASON_MIN, offeredMoves, reasonProblem, tidyReason } from './maintenance-format';
import type { MaintenanceReport } from './maintenance.model';
import { type MoveOutcome, ReportMovesService } from './report-moves.service';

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
  private readonly moves$ = inject(ReportMovesService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);
  private readonly resultBox = viewChild<ElementRef<HTMLElement>>('resultBox');
  private readonly reasonBox = viewChild<ElementRef<HTMLTextAreaElement>>('reasonBox');
  private readonly confirmBox = viewChild<ElementRef<HTMLElement>>('confirmBox');

  readonly report = input.required<MaintenanceReport>();

  constructor() {
    // What a move left unread while this detail was closed, or closed and opened again before the answer came.
    // `show` acknowledges what it shows, so this does not say a thing twice.
    effect(() => {
      const left = this.moves$.notice(this.report().id);
      if (!left) return;
      untracked(() => {
        this.moves$.acknowledge(left.id);
        this.say(left.text, left.warn);
      });
    });
  }
  /** Whether the report is the signed-in account's own. */
  readonly own = input(false);

  readonly max = REASON_MAX;
  readonly moves = computed(() => offeredMoves(this.report().status, this.own()));
  /** There is a move this account would have if the report were somebody else's. */
  readonly ownBlocked = computed(() => offeredMoves(this.report().status, false).length > this.moves().length);
  readonly step = signal<Move | null>(null);
  /** Taken from the service, so a detail closed and opened again still knows the report is moving. */
  readonly busy = computed(() => this.moves$.isBusy(this.report().id));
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

  /** One request at a time per report: a second click while one is out sends nothing, and the service does not start it. */
  run(move: Move): void {
    if (this.busy()) return;
    this.failure.set(null);
    this.moves$.run(this.report(), move, this.own(), this.reason()).pipe(takeUntilDestroyed(this.destroyRef)).subscribe((outcome) => this.show(outcome));
  }

  /**
   * What the move came to. While the same move can still be made the form stays open with what was typed and
   * the message inside it; otherwise it closes and the message goes to the result.
   */
  private show(outcome: MoveOutcome): void {
    this.moves$.acknowledge(outcome.id);
    if (outcome.keepForm && this.step() !== null) {
      this.failure.set(outcome.text);
      return;
    }
    this.step.set(null);
    this.reason.set('');
    this.touched.set(false);
    this.say(outcome.text, outcome.warn);
  }

  private say(text: string, warn: boolean): void {
    this.result.set({ text, warn });
    setTimeout(() => this.resultBox()?.nativeElement.focus());
  }
}
