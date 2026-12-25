import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, computed, inject, output, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import type { Observable } from 'rxjs';
import { AppHttpError } from '../../core/http/api-http-error';
import { t } from '../../core/i18n/i18n.service';
import { ClockService } from '../../core/clock/clock.service';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { placeText, statusLabel } from './desk-format';
import { type DeskProblem, deskMessage, deskProblem, outcomeUnknown } from './desk-problem';
import { DeliveryFormComponent } from './delivery-form.component';
import { type Delivery, type Place, REASON_MAX, REASON_MIN, type ReceptionClaim, reasonProblem } from './lost-and-found.model';
import { LostAndFoundService } from './lost-and-found.service';

type Action = 'confirm' | 'reject' | 'release' | 'deliver';
type Filter = 'PENDING' | 'CONFIRMED';
interface Check {
  claim: ReceptionClaim;
  /** The list the decision was taken in, not the one on the screen when its answer comes. */
  filter: Filter;
  problem: DeskProblem;
  /** A delivery, whose "gone" means the object may have been handed over. */
  delivery?: boolean;
}

/** What the desk does when the lock for too many wrong codes has no end the browser could read. */
const UNKNOWN_LOCK_SECONDS = 60;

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
  imports: [TranslatePipe, LocalDatePipe, DeliveryFormComponent],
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
          <option value="PENDING" [selected]="filter() === 'PENDING'">{{ 'Waiting for a decision' | t }}</option>
          <option value="CONFIRMED" [selected]="filter() === 'CONFIRMED'">{{ 'Confirmed, waiting to be collected' | t }}</option>
        </select>
      </div>

      @if (filter() === 'CONFIRMED') {
        <div class="field">
          <label for="claims-email-filter">{{ 'Find by the e-mail of who claims' | t }}</label>
          <input #emailBox id="claims-email-filter" type="search" autocomplete="off" spellcheck="false" [value]="emailFilter()" (input)="onEmailFilter($event)" />
        </div>
      }

      @if (result(); as done) {
        @if (done.delivery.claimId === done.chosen.id) {
          <div class="result" role="status" tabindex="-1" #resultBox>
            <h3>{{ 'Delivery confirmed' | t }}</h3>
            <p>{{ 'Hand over: {object}' | t: { object: done.delivery.item.categoryName } }}</p>
            <p class="text">{{ done.delivery.item.description }}</p>
            <p class="text-muted">{{ place(done.delivery.item.place) }}</p>
            <p>{{ 'Delivered to {email}' | t: { email: done.delivery.claimantEmail } }}</p>
            <div><button type="button" class="btn" (click)="closeResult()">{{ 'Done' | t }}</button></div>
          </div>
        } @else {
          <!-- The code closed another claim than the one chosen: nothing here says the chosen one was delivered. -->
          <div class="mismatch" role="alert" tabindex="-1" #resultBox>
            <h3 class="mismatch-title">{{ 'Do not hand over anything yet' | t }}</h3>
            <p class="mismatch-text">
              {{ 'This code was for the claim of {email}. Compare that e-mail with the identity card. Hand over the object below only if it matches. If it does not, keep it and tell whoever administers the portal, because the record is already marked as delivered. The claim you chose is still not delivered.' | t: { email: done.delivery.claimantEmail } }}
            </p>
            <p>{{ 'Object of that claim: {object}' | t: { object: done.delivery.item.categoryName } }}</p>
            <p class="text">{{ done.delivery.item.description }}</p>
            <p class="text-muted">{{ place(done.delivery.item.place) }}</p>
            <div><button type="button" class="btn" (click)="closeResult()">{{ 'Done' | t }}</button></div>
          </div>
        }
      }

      <p class="sr-only" role="status">{{ notice() }}</p>
      @if (notice()) {
        <p class="notice" aria-hidden="true">{{ notice() }}</p>
      }
      @if (deliveryError(); as refused) {
        @if (!formShown(refused.claimId)) {
          <!-- The form of that claim is not on the screen: this is the only place that says the object was not handed over. -->
          <p class="problem" role="alert">{{ 'The delivery of {claim} was not made. {reason}' | t: { claim: refused.name, reason: refused.text } }}</p>
        }
      }
      @for (alert of alerts(); track $index) {
        <p class="problem" role="alert">{{ alert.text }}</p>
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
      } @else if (visible().length === 0) {
        <p class="text-muted" role="status">{{ 'No claim read so far matches that e-mail.' | t }}</p>
        @if (nextCursor()) {
          <div>
            <button type="button" class="btn" [attr.aria-disabled]="loading()" (click)="more()">{{ 'Show more' | t }}</button>
          </div>
        }
      } @else {
        <ul class="list" [attr.aria-busy]="loading()">
          @for (claim of visible(); track claim.id) {
            <li class="claim">
              <div class="row-between">
                <strong>{{ claim.item.categoryName }}</strong>
                <span class="badge badge-neutral">{{ status(claim.status) }}</span>
              </div>
              <p class="email">
                {{ 'Claimant:' | t }} <strong class="mono">{{ claim.claimantEmail }}</strong>
                @if (claim.status === 'CONFIRMED') {
                  <span class="text-muted"> · {{ 'Compare it with the identity card.' | t }}</span>
                }
              </p>
              <div class="compare">
                <div class="side">
                  <h3>{{ 'What the claimant says' | t }}</h3>
                  <p class="text">{{ claim.claimDescription }}</p>
                </div>
                <div class="side">
                  <h3>{{ 'What was handed in' | t }}</h3>
                  <p class="text">{{ claim.item.description }}</p>
                  <p class="text-muted small">{{ place(claim.item.place) }} · {{ 'found {date}' | t: { date: (claim.item.foundAt | localDate) } }}</p>
                </div>
              </div>

              @if (rowError()[claim.id]; as text) {
                <p class="problem" role="alert">{{ text }}</p>
              }

              @if (delivering() === claim.id) {
                <app-delivery-form
                  [claim]="claim"
                  [lockedUntil]="lockedUntil()"
                  [lockKnown]="lockKnown()"
                  [busy]="deliveryBusy()"
                  [error]="deliveryError()?.claimId === claim.id ? deliveryError()!.text : ''"
                  (send)="sendCode($event, claim)"
                  (cancelled)="cancelDelivery(claim)"
                />
              } @else if (form()?.claimId === claim.id) {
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
                    <button type="button" class="btn" (click)="closeForm(claim, form()!.action)">{{ 'Cancel' | t }}</button>
                  </div>
                </form>
              } @else {
                <div class="actions">
                  @if (claim.status === 'PENDING') {
                    <button type="button" class="btn btn-primary" [id]="'act-confirm-' + claim.id" [attr.aria-label]="actionLabel('confirm', claim)" [attr.aria-disabled]="busy().has(claim.id)" (click)="confirm(claim)">{{ 'Confirm' | t }}</button>
                    <button type="button" class="btn" [id]="'act-reject-' + claim.id" [attr.aria-label]="actionLabel('reject', claim)" [attr.aria-disabled]="busy().has(claim.id)" (click)="openForm(claim, 'reject')">{{ 'Reject' | t }}</button>
                  }
                  @if (claim.status === 'CONFIRMED') {
                    <button type="button" class="btn btn-primary" [id]="'act-deliver-' + claim.id" [attr.aria-label]="actionLabel('deliver', claim)" (click)="startDelivery(claim)">{{ 'Deliver' | t }}</button>
                    <button type="button" class="btn" [id]="'act-release-' + claim.id" [attr.aria-label]="actionLabel('release', claim)" [attr.aria-disabled]="busy().has(claim.id)" (click)="openForm(claim, 'release')">{{ 'Release' | t }}</button>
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
    .result {
      display: grid;
      gap: 0.25rem;
      padding: 0.75rem 1rem;
      border: 2px solid var(--success);
      border-radius: 0.75rem;
      background: var(--success-bg);
      color: var(--success-strong);
    }
    .mismatch-title {
      font-size: 1.75rem;
      font-weight: 800;
      line-height: 1.2;
      color: var(--danger-strong);
    }
    .mismatch-text {
      font-size: 1rem;
    }
    .mismatch {
      display: grid;
      gap: 0.5rem;
      padding: 0.75rem 1rem;
      border: 3px solid var(--danger);
      border-radius: 0.75rem;
    }
    .warning {
      padding: 0.75rem 1rem;
      border: 3px solid var(--danger);
      border-radius: 0.5rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
      font-size: 1.25rem;
      font-weight: 700;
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
  /** What the screen could not settle on its own, each about one claim, until the person looks at it. */
  readonly alerts = signal<{ claimId: string; text: string }[]>([]);
  readonly notice = signal('');

  /** The claim whose delivery is open, and what the last delivery closed (for the person to read and dismiss). */
  readonly delivering = signal<string | null>(null);
  readonly result = signal<{ delivery: Delivery; chosen: ReceptionClaim } | null>(null);
  /** The desk's lock for too many wrong codes: account-wide, so it is here and not in a claim's form. */
  readonly lockedUntil = signal<number | null>(null);
  readonly lockKnown = signal(true);
  /** The delivery request is the panel's, so it survives the form closing; one at a time. */
  readonly deliveryBusy = signal(false);
  readonly deliveryError = signal<{ claimId: string; name: string; text: string } | null>(null);
  readonly emailFilter = signal('');
  private readonly clock = inject(ClockService);
  private readonly emailBox = viewChild<ElementRef<HTMLInputElement>>('emailBox');
  private readonly resultBox = viewChild<ElementRef<HTMLElement>>('resultBox');

  /** The claims on the screen, by the e-mail typed, when the list is of those waiting to be collected. Held in memory only. */
  readonly visible = computed(() => {
    const text = this.emailFilter().trim().toLowerCase();
    return this.filter() === 'CONFIRMED' && text ? this.claims().filter((c) => c.claimantEmail.toLowerCase().includes(text)) : this.claims();
  });

  readonly form = signal<{ claimId: string; action: 'reject' | 'release' } | null>(null);
  readonly reason = signal('');
  readonly reasonError = signal('');

  private generation = 0;
  private lastCursor: string | null = null;
  private lastReplace = true;
  /** Decisions whose result only a read of the list can tell: answered when the next full read ends, whichever read it is. */
  private checks: Check[] = [];
  /** A decision landed while a read was out: that read may bring the claim back as it was, so read once more. */
  private readAgain = false;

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

  place(place: Place): string {
    return placeText(place);
  }

  message(problem: DeskProblem): string {
    return deskMessage(problem, 'read');
  }

  setFilter(event: Event): void {
    this.alerts.set([]);
    this.delivering.set(null);
    this.emailFilter.set('');
    this.filter.set((event.target as HTMLSelectElement).value as Filter);
    this.claims.set([]);
    this.nextCursor.set(null);
    this.form.set(null);
    this.rowError.set({});
    this.notice.set('');
    // What a decision left unsure cannot be answered by the other list: say so now.
    this.settle(false, true);
    this.fetch(null, true);
  }

  refresh(): void {
    if (this.loading()) return;
    this.alerts.set([]);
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
   * Reads the claims again, or on from a cursor. A re-read after a write covers every claim already
   * on the screen (up to the 50 a page holds), so "it is no longer in the list" means what it says.
   */
  private fetch(cursor: string | null, replace: boolean): void {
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
          this.finished(replace, true);
        },
        error: (err: unknown) => {
          if (generation !== this.generation) return;
          this.loading.set(false);
          const problem = deskProblem(err instanceof AppHttpError ? err.apiError : null);
          if (this.claims().length === 0) this.problem.set(problem);
          else this.inlineProblem.set(problem);
          this.finished(replace, false);
        },
      });
  }

  private finished(replace: boolean, ok: boolean): void {
    if (this.readAgain) {
      // A decision landed while this read was out, so it may show the claim as it was.
      this.readAgain = false;
      this.fetch(null, true);
      return;
    }
    if (replace) this.settle(ok, false);
  }

  /** Says what became of each decision left unsure, now that the list has been read (or could not be). */
  private settle(ok: boolean, filterChanged: boolean): void {
    const checks = this.checks;
    this.checks = [];
    for (const check of checks) {
      this.alerts.update((all) => [...all.filter((a) => a.claimId !== check.claim.id), { claimId: check.claim.id, text: `${this.claimName(check.claim)}: ${this.outcome(check, ok, filterChanged)}` }]);
    }
    if (checks.length > 0) this.decided.emit();
  }

  private outcome(check: Check, ok: boolean, filterChanged: boolean): string {
    if (filterChanged || check.filter !== this.filter()) {
      return t('The list was changed before we could check it. Look at the object\'s history.');
    }
    const { kind } = check.problem;
    if (kind === 'conflict' || kind === 'notFound') {
      return `${deskMessage(check.problem, 'write')} ${ok ? t('We read the list again: check it before going on.') : t('We could not read the list again. Refresh before going on.')}`;
    }
    if (check.delivery) return this.deliveryOutcome(check, ok);
    if (!ok) {
      return t('We did not get an answer and could not read the list, so we do not know if it was done. Refresh and check before trying again.');
    }
    if (this.claims().some((c) => c.id === check.claim.id && c.status === check.claim.status)) {
      return t('We did not get an answer. We read the list again: the claim is still as it was, so it was not done. You can try again.');
    }
    if (this.nextCursor() !== null) {
      // Newest-first lists push a claim off the page when another arrives: absent is not gone.
      return t('We did not get an answer, and the claim is not on the part of the list we read, so we do not know if it was done. Check the object\'s history.');
    }
    return t('We did not get an answer. The claim is no longer in this list: it may have been your decision, somebody else\'s, or a cancellation by the person who claimed. Check the object\'s history.');
  }

  /** The code may have been spent and the object handed over: nothing here says it failed, or asks for another code, before the list says so. */
  private deliveryOutcome(check: Check, ok: boolean): string {
    if (!ok) {
      return t('We did not get an answer and could not read the list, so we do not know if the object was handed over. Check the object\'s history before asking for another code.');
    }
    if (this.claims().some((c) => c.id === check.claim.id && c.status === 'CONFIRMED')) {
      return t('We did not get an answer. We read the list again: the claim is still confirmed, so the object was not handed over. You can enter the code again.');
    }
    if (this.nextCursor() !== null) {
      return t('We did not get an answer, and the claim is not on the part of the list we read, so we do not know if the object was handed over. Check the object\'s history before asking for another code.');
    }
    return t('We did not get an answer. The claim is no longer in the confirmed list: the object may already have been handed over. Check the object\'s history before asking for another code.');
  }

  claimName(claim: ReceptionClaim): string {
    return `${claim.item.categoryName} (${claim.claimantEmail})`;
  }

  /** Each button says whose claim it is about: a row of "Confirm" is not a menu to hear. */
  actionLabel(action: Action, claim: ReceptionClaim): string {
    const name = this.claimName(claim);
    if (action === 'deliver') return t('Deliver the object of {claim}', { claim: name });
    return action === 'confirm' ? t('Confirm the claim of {claim}', { claim: name }) : action === 'reject' ? t('Reject the claim of {claim}', { claim: name }) : t('Release the claim of {claim}', { claim: name });
  }

  /** The "Deliver" shortcut at the top of the desk: the confirmed claims, with the box to find one by e-mail. */
  showDeliveries(): void {
    if (this.filter() !== 'CONFIRMED') {
      this.alerts.set([]);
      this.delivering.set(null);
      this.filter.set('CONFIRMED');
      this.claims.set([]);
      this.nextCursor.set(null);
      this.form.set(null);
      this.settle(false, true);
      this.fetch(null, true);
    }
    setTimeout(() => this.emailBox()?.nativeElement.focus());
  }

  onEmailFilter(event: Event): void {
    this.emailFilter.set((event.target as HTMLInputElement).value);
  }

  startDelivery(claim: ReceptionClaim): void {
    this.form.set(null);
    this.result.set(null);
    // What the last delivery said is not about this one.
    this.notice.set('');
    if (!this.deliveryBusy()) this.deliveryError.set(null);
    this.delivering.set(claim.id);
  }

  cancelDelivery(claim: ReceptionClaim): void {
    // With the request out the answer decides what comes next: the form is not closed under it.
    if (this.deliveryBusy()) return;
    this.delivering.set(null);
    setTimeout(() => (document.getElementById(`act-deliver-${claim.id}`) ?? document.getElementById('claims-title'))?.focus());
  }

  /** Sends the code the form handed up. The request lives here and is answered wherever the person is by then. */
  sendCode(code: string, claim: ReceptionClaim): void {
    if (this.deliveryBusy()) return;
    const until = this.lockedUntil();
    if (until !== null && this.clock.now() < until) return;
    this.deliveryBusy.set(true);
    this.deliveryError.set(null);
    this.notice.set('');
    this.service
      .deliver(code)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (delivery) => {
          this.deliveryBusy.set(false);
          this.delivered(delivery, claim);
        },
        error: (err: unknown) => {
          this.deliveryBusy.set(false);
          this.deliveryFailed(claim, deskProblem(err instanceof AppHttpError ? err.apiError : null));
        },
      });
  }

  private deliveryFailed(claim: ReceptionClaim, problem: DeskProblem): void {
    if (problem.kind === 'throttled') {
      this.lock(problem.seconds ?? null);
      // With the form on the screen its lock text says it; without it, the panel says nothing was delivered.
      if (!this.formShown(claim.id)) this.deliveryError.set({ claimId: claim.id, name: this.claimName(claim), text: deskMessage(problem, 'delivery') });
      return;
    }
    if (problem.kind === 'conflict' || problem.kind === 'notFound') {
      this.deliveryConflict(claim, problem);
      return;
    }
    // A busy answer says the code was not spent; any other that never arrived may have closed the delivery.
    if (problem.kind !== 'busy' && outcomeUnknown(problem)) {
      this.deliveryLost(claim);
      return;
    }
    this.deliveryError.set({ claimId: claim.id, name: this.claimName(claim), text: deskMessage(problem, 'delivery') });
  }

  /** Whether the delivery form of that claim is on the screen: open, and its row listed. */
  formShown(claimId: string): boolean {
    return this.delivering() === claimId && this.visible().some((c) => c.id === claimId);
  }

  private closeDeliveryOf(claim: ReceptionClaim): void {
    if (this.delivering() === claim.id) this.delivering.set(null);
  }

  delivered(delivery: Delivery, chosen: ReceptionClaim): void {
    this.closeDeliveryOf(chosen);
    // The code decides which delivery closed, not the claim that was chosen: the screen shows what the answer says.
    this.result.set({ delivery, chosen });
    // Only a delivery of the chosen claim is said to be done; otherwise the warning card speaks, and nothing green.
    this.notice.set(delivery.claimId === chosen.id ? t('Delivery confirmed: {claim}.', { claim: this.claimName(chosen) }) : '');
    if (this.loading()) this.readAgain = true;
    else this.fetch(null, true);
    this.decided.emit();
    setTimeout(() => this.resultBox()?.nativeElement.focus());
  }

  closeResult(): void {
    this.result.set(null);
    setTimeout(() => document.getElementById('claims-title')?.focus());
  }

  deliveryLost(claim: ReceptionClaim): void {
    this.closeDeliveryOf(claim);
    this.checks.push({ claim, filter: this.filter(), problem: { kind: 'failed' }, delivery: true });
    this.fetch(null, true);
  }

  deliveryConflict(claim: ReceptionClaim, problem: DeskProblem): void {
    this.closeDeliveryOf(claim);
    this.checks.push({ claim, filter: this.filter(), problem, delivery: true });
    this.fetch(null, true);
  }

  /** Locks every delivery form until the time the server gave; when the browser could not read it, a minute, and the text does not name a number. */
  lock(seconds: number | null): void {
    this.lockKnown.set(seconds !== null);
    this.lockedUntil.set(this.clock.now() + (seconds ?? UNKNOWN_LOCK_SECONDS) * 1000);
  }

  openForm(claim: ReceptionClaim, action: 'reject' | 'release'): void {
    if (this.busy().has(claim.id)) return;
    this.form.set({ claimId: claim.id, action });
    this.reason.set('');
    this.reasonError.set('');
    // The box does not exist until the next render; the person types straight away.
    setTimeout(() => this.reasonBox()?.nativeElement.focus());
  }

  /** Back to the button that opened the form, so the keyboard picks up where it left. */
  closeForm(claim: ReceptionClaim, action: 'reject' | 'release'): void {
    this.form.set(null);
    this.reasonError.set('');
    setTimeout(() => (document.getElementById(`act-${action}-${claim.id}`) ?? document.getElementById('claims-title'))?.focus());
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
    this.alerts.update((all) => all.filter((a) => a.claimId !== claim.id));
    this.notice.set('');
    // The list this decision is taken in: the filter may change before the answer comes.
    const filter = this.filter();
    const call: Observable<ReceptionClaim> =
      action === 'confirm' ? this.service.confirm(claim.id) : action === 'reject' ? this.service.reject(claim.id, reason) : this.service.release(claim.id, reason);
    call.pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: () => {
        this.free(claim.id);
        this.form.set(null);
        // It leaves this list: it is no longer in the state the list is of. If the filter changed
        // meanwhile that list is not on the screen, and the one that is has to be read again.
        if (filter === this.filter()) this.claims.update((claims) => claims.filter((c) => c.id !== claim.id));
        const claimName = this.claimName(claim);
        this.notice.set(
          action === 'confirm'
            ? t('Claim confirmed: {claim}.', { claim: claimName })
            : action === 'reject'
              ? t('Claim rejected: {claim}.', { claim: claimName })
              : t('Claim released, the object is in storage again: {claim}.', { claim: claimName }),
        );
        // A read that was already out may bring the claim back as it was: read once more when it ends.
        if (this.loading()) this.readAgain = true;
        else if (filter !== this.filter()) this.fetch(null, true);
        this.decided.emit();
        document.getElementById('claims-title')?.focus();
      },
      error: (err: unknown) => this.failed(claim, deskProblem(err instanceof AppHttpError ? err.apiError : null), filter),
    });
  }

  private free(claimId: string): void {
    this.busy.update((set) => {
      const next = new Set(set);
      next.delete(claimId);
      return next;
    });
  }

  private failed(claim: ReceptionClaim, problem: DeskProblem, filter: Filter): void {
    this.free(claim.id);
    if (problem.kind === 'conflict' || problem.kind === 'notFound' || outcomeUnknown(problem)) {
      // Somebody else got there first, it is the caller's own claim, or the answer never came: the
      // screen says nothing until the list has been read, and then says what that read showed.
      if (problem.kind === 'conflict' || problem.kind === 'notFound') this.form.set(null);
      this.checks.push({ claim, filter, problem });
      this.fetch(null, true);
      return;
    }
    this.rowError.update((all) => ({ ...all, [claim.id]: deskMessage(problem, 'write') }));
  }
}
