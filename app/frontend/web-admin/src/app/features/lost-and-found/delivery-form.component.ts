import { ChangeDetectionStrategy, Component, ElementRef, computed, effect, inject, input, output, signal, untracked, viewChild } from '@angular/core';
import { ClockService } from '../../core/clock/clock.service';
import { t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { deskMessage, waitText } from './desk-problem';
import type { ReceptionClaim } from './lost-and-found.model';

/** Eight characters from the alphabet without lookalikes (no 0, O, 1, I, L), as the contract has them. */
const CODE_SHAPE = /^[A-HJ-KM-NP-Z2-9]{8}$/;

/**
 * Closes a delivery: first the claimant's e-mail, to hold against the identity card, and only then
 * the field for the code the person shows.
 *
 * <p>The code is typed here, goes out in the body of one request and is gone: the field is emptied
 * after every attempt, whatever the answer, and it is never in the address, the console or the
 * browser's storage. A wrong, an expired and a used code are one `403` and the screen says one thing.
 * Ten wrong codes lock the desk's account (`429`, even for a right code): the form stays shut until
 * the time the server gave, with no offer to try before then.
 *
 * <p>The request does not live here: the form only hands the code up, and the panel sends it and shows
 * the answer wherever the person is by then. A form that is closed, filtered away or re-rendered must
 * not cancel a request that may already have handed an object over.
 */
@Component({
  selector: 'app-delivery-form',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="delivery stack" role="group" [attr.aria-labelledby]="'delivery-title-' + claim().id">
      @if (step() === 'identity') {
        <h3 [id]="'delivery-title-' + claim().id">{{ 'Check the identity card' | t }}</h3>
        <p class="who mono" [attr.aria-label]="whoLabel()">{{ claim().claimantEmail }}</p>
        <p class="text-muted">{{ 'Compare this e-mail with the identity card of the person at the desk. Ask for the code only if it matches.' | t }}</p>
        <div class="actions">
          <button #next type="button" class="btn btn-primary" (click)="toCode()">{{ 'It matches: ask for the code' | t }}</button>
          <button type="button" class="btn" (click)="cancel()">{{ 'Cancel' | t }}</button>
        </div>
      } @else {
        <h3 [id]="'delivery-title-' + claim().id">{{ 'Code the person shows' | t }}</h3>
        <p class="text-muted who-small">{{ 'Delivering to {email}' | t: { email: claim().claimantEmail } }}</p>
        @if (lockText(); as text) {
          <!-- Not a live region: the time left changes every second and is not to be read out each time. -->
          <p class="problem">{{ text }}</p>
        } @else if (reopenText(); as text) {
          <p class="text-muted" aria-hidden="true">{{ text }}</p>
        }
        <p class="sr-only" role="status">{{ announcement() }}</p>
        <form (submit)="submit($event)" novalidate class="stack">
          <label [for]="'delivery-code-' + claim().id">{{ 'Code (8 letters and numbers)' | t }}</label>
          <input
            #codeBox
            class="code-input mono"
            [id]="'delivery-code-' + claim().id"
            type="text"
            name="delivery-code"
            autocomplete="off"
            autocapitalize="characters"
            autocorrect="off"
            spellcheck="false"
            maxlength="16"
            [readOnly]="locked()"
            [attr.aria-disabled]="locked() || busy()"
            [attr.aria-invalid]="shown() ? 'true' : null"
            [attr.aria-describedby]="shown() ? 'delivery-error-' + claim().id : null"
            [value]="code()"
            (input)="onInput($event)"
          />
          @if (shown(); as text) {
            <p class="problem" [id]="'delivery-error-' + claim().id" role="alert">{{ text }}</p>
          }
          <div class="actions">
            <button type="submit" class="btn btn-primary" [attr.aria-disabled]="locked() || busy()">
              {{ busy() ? ('Closing…' | t) : ('Close the delivery' | t) }}
            </button>
            <button type="button" class="btn" [attr.aria-disabled]="busy()" (click)="cancel()">{{ 'Cancel' | t }}</button>
          </div>
        </form>
      }
    </div>
  `,
  styles: `
    h3,
    p {
      margin: 0;
    }
    .delivery {
      padding: 0.75rem 1rem;
      border: 2px solid var(--primary-brand);
      border-radius: 0.75rem;
    }
    .who {
      font-size: 1.5rem;
      font-weight: 700;
      overflow-wrap: anywhere;
    }
    .who-small {
      overflow-wrap: anywhere;
    }
    .code-input {
      font-size: 2rem;
      letter-spacing: 0.15em;
      text-transform: uppercase;
      width: 100%;
      max-width: 22rem;
    }
    .actions {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
    }
    button[aria-disabled='true'] {
      opacity: 0.7;
      cursor: not-allowed;
    }
    .problem {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--danger);
      border-radius: 0.5rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
    }
  `,
})
export class DeliveryFormComponent {
  private readonly clock = inject(ClockService);
  private readonly codeBox = viewChild<ElementRef<HTMLInputElement>>('codeBox');

  readonly claim = input.required<ReceptionClaim>();
  /** When the desk's lock ends (epoch milliseconds), or null when it is not locked. Account-wide, so it belongs to the parent. */
  readonly lockedUntil = input<number | null>(null);
  /** The seconds the server asked to wait, when the browser could read them. */
  readonly lockKnown = input(true);

  /** A request is out (the panel's): nothing more is sent and the form cannot be closed. */
  readonly busy = input(false);
  /** What the panel has to say about the last attempt, when it is one the person can act on here. */
  readonly error = input('');

  /** The code, once, in the body of the request the panel sends. */
  readonly send = output<string>();
  readonly cancelled = output<void>();

  readonly step = signal<'identity' | 'code'>('identity');
  readonly code = signal('');
  private sent = false;
  private readonly localError = signal('');
  readonly shown = computed(() => this.localError() || this.error());

  constructor() {
    // When the answer is in, the cursor goes back to the empty field.
    effect(() => {
      if (!this.busy() && untracked(() => this.sent)) {
        this.sent = false;
        this.refocus();
      }
    });
  }

  readonly locked = computed(() => {
    const until = this.lockedUntil();
    return until !== null && this.clock.now() < until;
  });

  private readonly left = computed(() => {
    const until = this.lockedUntil();
    return until === null ? 0 : Math.max(0, Math.ceil((until - this.clock.now()) / 1000));
  });

  /** What is said while locked: the time left when the server gave it, "a few minutes" when it did not. */
  readonly lockText = computed(() => {
    if (!this.locked()) return '';
    return this.lockKnown()
      ? t('Too many wrong codes. This desk is locked, even for a right code. Wait {time} before trying again.', { time: waitText(this.left()) })
      : t('Too many wrong codes. This desk is locked for a few minutes, even for a right code. Wait before trying again.');
  });

  /** When the time was not known, the end of the guess is not "open again": it may last longer. */
  readonly reopenText = computed(() =>
    this.lockedUntil() !== null && !this.locked() && !this.lockKnown()
      ? t('We do not know if the desk is open again. You can try again; if it is still locked, wait a few minutes.')
      : '',
  );

  /** Said once when the lock starts and once when it ends, not every second. */
  readonly announcement = computed(() => {
    if (this.lockedUntil() === null) return '';
    if (this.locked()) return t('The desk is locked for too many wrong codes.');
    return this.lockKnown() ? t('The desk is open again. You can enter a code.') : this.reopenText();
  });

  whoLabel(): string {
    return t('E-mail of the person who claims: {email}', { email: this.claim().claimantEmail });
  }

  toCode(): void {
    this.step.set('code');
    setTimeout(() => this.codeBox()?.nativeElement.focus());
  }

  onInput(event: Event): void {
    const input = event.target as HTMLInputElement;
    // What is typed or pasted becomes the code's alphabet: capitals, no spaces or dashes from dictating it.
    const code = input.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 16);
    input.value = code;
    this.code.set(code);
    if (this.localError()) this.localError.set('');
  }

  cancel(): void {
    // While the request is out the form stays: its answer decides what comes next.
    if (this.busy()) return;
    this.cancelled.emit();
  }

  submit(event: Event): void {
    event.preventDefault();
    // A second Enter while one is out, or a locked desk, sends nothing.
    if (this.busy() || this.locked()) return;
    const code = this.code();
    if (!CODE_SHAPE.test(code)) {
      this.localError.set(deskMessage({ kind: 'invalid', message: '' }, 'delivery'));
      this.refocus();
      return;
    }
    this.localError.set('');
    this.sent = true;
    // The code leaves the field now, whatever the answer: it is not kept to be tried again.
    this.empty();
    this.send.emit(code);
  }

  private empty(): void {
    this.code.set('');
    const box = this.codeBox()?.nativeElement;
    if (box) box.value = '';
  }

  private refocus(): void {
    setTimeout(() => this.codeBox()?.nativeElement.focus());
  }
}
