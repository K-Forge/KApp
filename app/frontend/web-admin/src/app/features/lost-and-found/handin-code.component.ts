import { formatDate } from '@angular/common';
import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, afterNextRender, computed, effect, inject, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ClockService } from '../../core/clock/clock.service';
import { AppHttpError } from '../../core/http/api-http-error';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { locale, t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskMessage, deskProblem } from './desk-problem';
import { codeGroups } from './desk-format';
import type { HandInCode } from './lost-and-found.model';
import { LostAndFoundService } from './lost-and-found.service';

/**
 * Generates the code a finder needs to hand an object in, and shows it big enough to be read aloud.
 *
 * <p>The most frequent thing the desk does, so the button takes the focus when the page opens and
 * Enter makes a code. The focus stays on the button afterwards: the next finder is one more Enter.
 *
 * <p><strong>The code lives in one signal of this component and nowhere else.</strong> It is not
 * put in the address, the console, the browser's storage or the clipboard; it is dropped when it
 * expires, when the person hides it, and when the page closes. Coming back to the page shows no code:
 * the server does not keep it either, only a hash.
 */
@Component({
  selector: 'app-handin-code',
  imports: [TranslatePipe, LocalDatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="card stack" aria-labelledby="handin-title">
      <h2 id="handin-title">{{ 'Code for a finder' | t }}</h2>
      <p class="text-muted lead">
        {{ 'Give it to whoever is handing an object in. It works once and lasts 15 minutes.' | t }}
      </p>

      <div class="actions">
        <button #issue type="button" class="btn btn-primary big" [attr.aria-disabled]="busy()" (click)="issueCode()">
          {{ busy() ? ('Generating…' | t) : ('Generate a code' | t) }}
        </button>
        @if (issued()) {
          <button type="button" class="btn" (click)="hide()">{{ 'Hide the code' | t }}</button>
        }
      </div>

      @if (issued(); as code) {
        <div class="code-box" role="group" [attr.aria-label]="spoken()">
          @for (group of groups(); track $index) {
            <span class="code-group mono" aria-hidden="true">{{ group }}</span>
          }
        </div>
        <p class="text-muted" aria-hidden="true">
          {{ 'Valid until {time}' | t: { time: (code.expiresAt | localDate: 'HH:mm') } }} · {{ countdown() }}
        </p>
      }

      <!-- Said once when the code is ready and once when it lapses; the ticking above is not read out. -->
      <p class="sr-only" role="status">{{ announcement() }}</p>

      @if (problem(); as p) {
        <p class="problem" role="alert">{{ message(p) }}</p>
      }
    </section>
  `,
  styles: `
    .lead,
    h2 {
      margin: 0;
    }
    .actions {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
    }
    /* Not [disabled]: that would take the focus off the button, and the next finder is one more Enter. */
    button[aria-disabled='true'] {
      opacity: 0.7;
      cursor: progress;
    }
    .big {
      font-size: 1.1rem;
      padding: 0.75rem 1.5rem;
    }
    .code-box {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem 2rem;
      padding: 1rem 1.25rem;
      border: 2px solid var(--primary-brand);
      border-radius: 0.75rem;
      width: fit-content;
    }
    .code-group {
      font-size: 3.25rem;
      font-weight: 700;
      letter-spacing: 0.12em;
      line-height: 1.1;
    }
    .problem {
      margin: 0;
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--danger);
      border-radius: 0.5rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
    }
  `,
})
export class HandInCodeComponent {
  private readonly service = inject(LostAndFoundService);
  private readonly clock = inject(ClockService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly button = viewChild<ElementRef<HTMLButtonElement>>('issue');

  readonly issued = signal<HandInCode | null>(null);
  readonly busy = signal(false);
  readonly problem = signal<DeskProblem | null>(null);
  private readonly lapsed = signal(false);

  readonly groups = computed(() => {
    const code = this.issued();
    return code ? codeGroups(code.code) : [];
  });

  /** For a screen reader, letter by letter: `K 7 Q M 2 X R P`. */
  readonly spoken = computed(() => {
    const code = this.issued();
    return code ? t('Code: {letters}', { letters: code.code.split('').join(' ') }) : '';
  });

  /** From the answer's own expiry, never from a fixed 15 minutes. */
  private readonly left = computed(() => {
    const code = this.issued();
    return code ? Math.max(0, Math.ceil((Date.parse(code.expiresAt) - this.clock.now()) / 1000)) : 0;
  });

  readonly countdown = computed(() => {
    const seconds = this.left();
    return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
  });

  readonly announcement = computed(() => {
    const code = this.issued();
    if (code) return t('The code is ready. It lasts until {time}.', { time: formatDate(code.expiresAt, 'HH:mm', locale()) });
    return this.lapsed() ? t('The code expired. Generate another one.') : '';
  });

  constructor() {
    afterNextRender(() => this.button()?.nativeElement.focus());
    effect(() => {
      if (this.issued() && this.left() === 0) {
        this.issued.set(null);
        this.lapsed.set(true);
      }
    });
    this.destroyRef.onDestroy(() => this.issued.set(null));
  }

  issueCode(): void {
    // A second Enter while the first is still out must not make a second code.
    if (this.busy()) return;
    this.busy.set(true);
    this.problem.set(null);
    this.lapsed.set(false);
    this.service.issueHandInCode().pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: (code) => {
        this.busy.set(false);
        this.issued.set(code);
      },
      error: (err: unknown) => {
        // The code on the screen is still good: the contract does not say a new one replaces it.
        this.busy.set(false);
        this.problem.set(deskProblem(err instanceof AppHttpError ? err.apiError : null));
      },
    });
  }

  hide(): void {
    this.issued.set(null);
    this.button()?.nativeElement.focus();
  }

  message(problem: DeskProblem): string {
    return deskMessage(problem, 'write');
  }
}
