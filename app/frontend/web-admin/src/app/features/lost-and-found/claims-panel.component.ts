import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, output, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import type { Observable } from 'rxjs';
import { AppHttpError } from '../../core/http/api-http-error';
import { t } from '../../core/i18n/i18n.service';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { placeText, statusLabel } from './desk-format';
import { type DeskProblem, deskMessage, deskProblem, outcomeUnknown } from './desk-problem';
import { REASON_MAX, REASON_MIN, type ReceptionClaim, reasonProblem } from './lost-and-found.model';
import { LostAndFoundService } from './lost-and-found.service';

type Action = 'confirm' | 'reject' | 'release';
type Filter = 'PENDING' | 'CONFIRMED';

/**
 * The queue of claims: the claimant's description beside the object's, and the claimant's e-mail to hold
 * against an identity card, with the three decisions Reception takes.
 *
 * <p>What the screen never does after a write is trust its own picture of the list:
 * <ul>
 *   <li>a `409` covers three causes the contract keeps together, so none is named: the claim is read
 *       again and the screen says what could have happened;</li>
 *   <li>when the answer never came (no network, a `5xx`) nobody knows whether the decision was
 *       applied, so the list is read again and the screen says what it found before anything is
 *       offered again.</li>
 * </ul>
 * The reason of a rejection or a release is for Reception only: the person who claims is told the claim was
 * rejected, or cancelled, and not why. Descriptions and e-mails stay in this component's signals.
 */
@Component({
  selector: 'app-claims-panel',
  imports: [TranslatePipe, LocalDatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="card stack" aria-labelledby="claims-title">
      <div class="row-between">
        <h2 id="claims-title" #heading tabindex="-1">{{ 'Claims' | t }}</h2>
        <button type="button" class="btn btn-sm" [attr.aria-disabled]="loading()" (click)="refresh()">{{ 'Refresh' | t }}</button>
      </div>

      <div class="field">
        <label for="claims-filter">{{ 'Show' | t }}</label>
        <select id="claims-filter" (change)="setFilter($event)">
          <option value="PENDING">{{ 'Waiting for a decision' | t }}</option>
          <option value="CONFIRMED">{{ 'Confirmed, waiting to be collected' | t }}</option>
        </select>
      </div>

      <p class="sr-only" role="status">{{ notice() }}</p>
      @if (notice()) {
        <p class="notice" aria-hidden="true">{{ notice() }}</p>
      }
      @if (alert(); as text) {
        <p class="problem" role="alert">{{ text }}</p>
      }

      @if (problem(); as p) {
        <div class="problem" role="alert">
          <p>{{ message(p) }}</p>
          <button type="button" class="btn btn-sm" (click)="retry()">{{ 'Try again' | t }}</button>
        </div>
      } @else if (loading() && claims().length === 0) {
        <p role="status">{{ 'Loading…' | t }}</p>
      } @else if (claims().length === 0) {
        <p class="text-muted" role="status">
          {{ emptyText() }}
        </p>
      } @else {
        <ul class="list" [attr.aria-busy]="loading()">
          @for (claim of claims(); track claim.id) {
            <li class="claim">
              <div class="row-between">
                <strong>{{ claim.item.categoryName }}</strong>
                <span class="badge badge-neutral">{{ status(claim.status) }}</span>
              </div>
              <p class="email">
                {{ 'Claimant:' | t }} <strong class="mono">{{ claim.claimantEmail }}</strong>
                <span class="text-muted"> · {{ 'Compare it with the identity card.' | t }}</span>
              </p>
              <div class="compare">
                <div class="side">
                  <h3>{{ 'What the claimant says' | t }}</h3>
                  <p class="text">{{ claim.claimDescription }}</p>
                </div>
                <div class="side">
                  <h3>{{ 'What was handed in' | t }}</h3>
                  <p class="text">{{ claim.item.description }}</p>
                  <p class="text-muted small">{{ place(claim) }} · {{ 'found {date}' | t: { date: (claim.item.foundAt | localDate) } }}</p>
                </div>
              </div>

              @if (rowError()[claim.id]; as text) {
                <p class="problem" role="alert">{{ text }}</p>
              }

              @if (form()?.claimId === claim.id; as _open) {
                <form class="reason" (submit)="submitReason($event, claim)" novalidate>
                  <label [for]="'reason-' + claim.id">{{ form()!.action === 'reject' ? ('Why it is rejected' | t) : ('Why it is released' | t) }}</label>
                  <p class="text-muted small" [id]="'reason-help-' + claim.id">
                    {{ reasonHelp() }}
                  </p>
                  <textarea
                    #reasonBox
                    [id]="'reason-' + claim.id"
                    rows="3"
                    [attr.maxlength]="max"
                    [attr.aria-invalid]="reasonError() ? 'true' : null"
                    [attr.aria-describedby]="'reason-help-' + claim.id + (reasonError() ? ' reason-error-' + claim.id : '')"
                    [value]="reason()"
                    (input)="onReason($event)"
                  ></textarea>
                  <p class="text-muted small">{{ reason().trim().length }} / {{ max }}</p>
                  @if (reasonError(); as text) {
                    <p class="problem" [id]="'reason-error-' + claim.id" role="alert">{{ text }}</p>
                  }
                  <div class="actions">
                    <button type="submit" class="btn btn-danger" [attr.aria-disabled]="busy().has(claim.id)">
                      {{ form()!.action === 'reject' ? ('Reject the claim' | t) : ('Release the object' | t) }}
                    </button>
                    <button type="button" class="btn" (click)="closeForm()">{{ 'Cancel' | t }}</button>
                  </div>
                </form>
              } @else {
                <div class="actions">
                  @if (claim.status === 'PENDING') {
                    <button type="button" class="btn btn-primary" [attr.aria-disabled]="busy().has(claim.id)" (click)="confirm(claim)">{{ 'Confirm' | t }}</button>
                    <button type="button" class="btn" [attr.aria-disabled]="busy().has(claim.id)" (click)="openForm(claim, 'reject')">{{ 'Reject' | t }}</button>
                  }
                  @if (claim.status === 'CONFIRMED') {
                    <button type="button" class="btn" [attr.aria-disabled]="busy().has(claim.id)" (click)="openForm(claim, 'release')">{{ 'Release' | t }}</button>
                  }
                </div>
              }
            </li>
          }
        </ul>
        @if (inlineProblem(); as p) {
          <div class="problem" role="alert">
            <p>{{ message(p) }}</p>
            <button type="button" class="btn btn-sm" (click)="retry()">{{ 'Try again' | t }}</button>
          </div>
        }
        @if (nextCursor() && !inlineProblem()) {
          <div>
            <button type="button" class="btn" [attr.aria-disabled]="loading()" (click)="more()">{{ 'Show more' | t }}</button>
          </div>
        }
      }
    </section>
  `,
  styles: `
    h2,
    h3,
    p {
      margin: 0;
    }
    h3 {
      font-size: 0.875rem;
      font-weight: 600;
      color: var(--text-muted);
    }
    .field {
      margin-bottom: 0;
      max-width: 22rem;
    }
    .list {
      list-style: none;
      margin: 0;
      padding: 0;
      display: grid;
      gap: 0.75rem;
    }
    .claim {
      display: grid;
      gap: 0.5rem;
      padding: 0.75rem 1rem;
      border: 1px solid var(--border);
      border-radius: 0.75rem;
    }
    .compare {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(16rem, 1fr));
      gap: 0.75rem;
    }
    .side {
      display: grid;
      gap: 0.25rem;
      align-content: start;
      padding: 0.5rem 0.75rem;
      border-radius: 0.5rem;
      background: var(--surface-2, rgba(127, 127, 127, 0.08));
    }
    .text {
      white-space: pre-wrap;
      overflow-wrap: anywhere;
    }
    .small {
      font-size: 0.875rem;
    }
    .actions {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
    }
    button[aria-disabled='true'] {
      opacity: 0.7;
      cursor: progress;
    }
    .reason {
      display: grid;
      gap: 0.25rem;
    }
    .reason textarea {
      width: 100%;
      font: inherit;
    }
    .notice {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--success);
      border-radius: 0.5rem;
      background: var(--success-bg);
      color: var(--success-strong);
    }
    .problem {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--danger);
      border-radius: 0.5rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
    }
    div.problem {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem 1rem;
      align-items: center;
    }
  `,
})
export class ClaimsPanelComponent {
  private readonly service = inject(LostAndFoundService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly heading = viewChild<ElementRef<HTMLElement>>('heading');
  private readonly reasonBox = viewChild<ElementRef<HTMLTextAreaElement>>('reasonBox');

  /** Something changed that the objects list shows too: it reads itself again. */
  readonly decided = output<void>();

  readonly max = REASON_MAX;
  readonly status = statusLabel;

  readonly filter = signal<Filter>('PENDING');
  readonly claims = signal<ReceptionClaim[]>([]);
  readonly nextCursor = signal<string | null>(null);
  readonly loading = signal(false);
  readonly problem = signal<DeskProblem | null>(null);
  readonly inlineProblem = signal<DeskProblem | null>(null);

  readonly busy = signal<ReadonlySet<string>>(new Set());
  readonly rowError = signal<Record<string, string>>({});
  readonly alert = signal('');
  readonly notice = signal('');

  readonly form = signal<{ claimId: string; action: 'reject' | 'release' } | null>(null);
  readonly reason = signal('');
  readonly reasonError = signal('');

  private generation = 0;
  private lastCursor: string | null = null;
  private lastReplace = true;

  constructor() {
    this.fetch(null, true);
  }

  emptyText(): string {
    return this.filter() === 'PENDING' ? t('No claims are waiting for a decision.') : t('Nobody is waiting to collect an object.');
  }

  /** Said before they write: who will and will not read the reason. */
  reasonHelp(): string {
    return this.form()?.action === 'reject'
      ? t('Only Reception sees this reason. The person who claims is only told the claim was rejected, and nothing more.')
      : t('Only Reception sees this reason. The person who claims is told the claim was cancelled, and not why.');
  }

  place(claim: ReceptionClaim): string {
    return placeText(claim.item.place);
  }

  message(problem: DeskProblem): string {
    return deskMessage(problem, 'read');
  }

  setFilter(event: Event): void {
    this.filter.set((event.target as HTMLSelectElement).value as Filter);
    this.claims.set([]);
    this.nextCursor.set(null);
    this.form.set(null);
    this.rowError.set({});
    this.alert.set('');
    this.notice.set('');
    this.fetch(null, true);
  }

  refresh(): void {
    if (this.loading()) return;
    this.fetch(null, true);
  }

  more(): void {
    if (this.loading()) return;
    this.fetch(this.nextCursor(), false);
  }

  retry(): void {
    this.fetch(this.lastCursor, this.lastReplace);
  }

  /**
   * Reads the claims again, or on from a cursor. `limit` lets a re-read after a write cover every
   * claim already on the screen, so "it is no longer in the list" means what it says.
   */
  private fetch(cursor: string | null, replace: boolean, then?: (ok: boolean) => void): void {
    this.lastCursor = cursor;
    this.lastReplace = replace;
    const generation = ++this.generation;
    this.loading.set(true);
    this.problem.set(null);
    this.inlineProblem.set(null);
    const limit = replace ? Math.min(50, Math.max(20, this.claims().length)) : undefined;
    this.service
      .claims({ status: this.filter(), cursor, limit })
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (page) => {
          if (generation !== this.generation) return;
          this.claims.update((claims) => (replace ? page.items : [...claims, ...page.items]));
          this.nextCursor.set(page.nextCursor);
          this.loading.set(false);
          then?.(true);
        },
        error: (err: unknown) => {
          if (generation !== this.generation) return;
          this.loading.set(false);
          const problem = deskProblem(err instanceof AppHttpError ? err.apiError : null);
          if (this.claims().length === 0) this.problem.set(problem);
          else this.inlineProblem.set(problem);
          then?.(false);
        },
      });
  }

  openForm(claim: ReceptionClaim, action: 'reject' | 'release'): void {
    if (this.busy().has(claim.id)) return;
    this.form.set({ claimId: claim.id, action });
    this.reason.set('');
    this.reasonError.set('');
    // The box does not exist until the next render; the person types straight away.
    setTimeout(() => this.reasonBox()?.nativeElement.focus());
  }

  closeForm(): void {
    this.form.set(null);
    this.reasonError.set('');
    setTimeout(() => document.getElementById('claims-title')?.focus());
  }

  onReason(event: Event): void {
    this.reason.set((event.target as HTMLTextAreaElement).value);
    if (this.reasonError()) this.reasonError.set(this.reasonText());
  }

  private reasonText(): string {
    const problem = reasonProblem(this.reason());
    if (problem === null) return '';
    return problem === 'short'
      ? t('Write at least {min} characters.', { min: REASON_MIN })
      : t('Write no more than {max} characters.', { max: REASON_MAX });
  }

  confirm(claim: ReceptionClaim): void {
    this.decide(claim, 'confirm');
  }

  submitReason(event: Event, claim: ReceptionClaim): void {
    event.preventDefault();
    const form = this.form();
    if (!form || form.claimId !== claim.id) return;
    const error = this.reasonText();
    this.reasonError.set(error);
    if (error) {
      this.reasonBox()?.nativeElement.focus();
      return;
    }
    this.decide(claim, form.action, this.reason());
  }

  private decide(claim: ReceptionClaim, action: Action, reason = ''): void {
    // A second click while the first is out must not send a second decision.
    if (this.busy().has(claim.id)) return;
    this.busy.update((set) => new Set(set).add(claim.id));
    this.rowError.update(({ [claim.id]: _old, ...rest }) => rest);
    this.alert.set('');
    this.notice.set('');
    const call: Observable<ReceptionClaim> =
      action === 'confirm' ? this.service.confirm(claim.id) : action === 'reject' ? this.service.reject(claim.id, reason) : this.service.release(claim.id, reason);
    call.pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: () => {
        this.free(claim.id);
        this.form.set(null);
        // It leaves this list: it is no longer in the state the list is of.
        this.claims.update((claims) => claims.filter((c) => c.id !== claim.id));
        this.notice.set(
          action === 'confirm' ? t('Claim confirmed.') : action === 'reject' ? t('Claim rejected.') : t('Claim released: the object is in storage again.'),
        );
        this.decided.emit();
        document.getElementById('claims-title')?.focus();
      },
      error: (err: unknown) => this.failed(claim, deskProblem(err instanceof AppHttpError ? err.apiError : null)),
    });
  }

  private free(claimId: string): void {
    this.busy.update((set) => {
      const next = new Set(set);
      next.delete(claimId);
      return next;
    });
  }

  private failed(claim: ReceptionClaim, problem: DeskProblem): void {
    this.free(claim.id);
    if (problem.kind === 'conflict' || problem.kind === 'notFound') {
      // Somebody else got there first, or it is the caller's own claim: not named, since the
      // contract keeps the cases together. What the list says now is what the person sees.
      this.form.set(null);
      this.alert.set(deskMessage(problem, 'write'));
      this.decided.emit();
      this.fetch(null, true);
      return;
    }
    if (outcomeUnknown(problem)) {
      // No answer: it may have been applied. Read first, then say what the list shows.
      const wasThere = this.claims().length <= 50;
      this.fetch(null, true, (ok) => {
        this.decided.emit();
        if (!ok || !wasThere) {
          this.alert.set(t('We did not get an answer and could not read the list, so we do not know if it was done. Refresh and check before trying again.'));
        } else if (this.claims().some((c) => c.id === claim.id && c.status === claim.status)) {
          this.alert.set(t('We did not get an answer. We read the list again: the claim is still as it was, so it was not done. You can try again.'));
        } else {
          this.alert.set(t('We did not get an answer. We read the list again: the claim is no longer here, so the decision was applied, by you or by somebody else. Check the object\'s history.'));
          this.form.set(null);
        }
      });
      return;
    }
    this.rowError.update((all) => ({ ...all, [claim.id]: deskMessage(problem, 'write') }));
  }
}
