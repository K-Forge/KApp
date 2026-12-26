import { ChangeDetectionStrategy, Component, DestroyRef, computed, effect, inject, input, signal, untracked } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskProblem, maintenanceMessage } from './maintenance-problem';
import { actorText, eventLabel, statusLabel } from './maintenance-format';
import type { HistoryEvent, MaintenanceReport } from './maintenance.model';
import { MaintenanceService } from './maintenance.service';

type Loaded = { state: 'loading' } | { state: 'ready'; events: HistoryEvent[] } | { state: 'problem'; problem: DeskProblem };

/**
 * A report's history, folded away and read only when it is opened: what happened, when, from which state to
 * which, oldest first as it arrives, and the reason of a dismissal. Not read, being read, empty and could not
 * be read are four different things on the screen. Who did each thing is said as "You", "Whoever sent the
 * report" or "Another person from maintenance": the contract gives an id and no name, and the id is not shown.
 * After a move, an open history is read again.
 */
@Component({
  selector: 'app-report-history',
  imports: [TranslatePipe, LocalDatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="stack">
      <button type="button" class="btn btn-sm toggle" [attr.aria-expanded]="open()" [attr.aria-controls]="'history-' + report().id" (click)="toggle()">
        {{ open() ? ('Hide the history' | t) : ('See the history' | t) }}
      </button>
      @if (open()) {
        <div [id]="'history-' + report().id" class="history">
          @switch (loaded().state) {
            @case ('loading') {
              <p role="status">{{ 'Loading…' | t }}</p>
            }
            @case ('problem') {
              <div class="problem" role="alert">
                <p>{{ problemText() }}</p>
                <button type="button" class="btn btn-sm" (click)="load()">{{ 'Try again' | t }}</button>
              </div>
            }
            @case ('ready') {
              @if (events().length === 0) {
                <p class="text-muted" role="status">{{ 'This report has no history yet.' | t }}</p>
              } @else {
                <ol>
                  @for (event of events(); track event.id) {
                    <li>
                      <strong>{{ label(event.type) }}</strong>
                      <span class="text-muted">
                        · {{ event.at | localDate }} · {{ actor(event) }}
                        @if (event.fromStatus) {
                          · {{ 'From {from} to {to}' | t: { from: status(event.fromStatus), to: status(event.toStatus) } }}
                        } @else {
                          · {{ 'Now {to}' | t: { to: status(event.toStatus) } }}
                        }
                      </span>
                      @if (event.reason) {
                        <p class="reason">{{ 'Reason' | t }}: {{ event.reason }}</p>
                      }
                    </li>
                  }
                </ol>
              }
            }
          }
        </div>
      }
    </div>
  `,
  styles: `
    p {
      margin: 0;
    }
    .toggle {
      justify-self: start;
      align-self: flex-start;
    }
    ol {
      margin: 0;
      padding-left: 1.25rem;
      display: grid;
      gap: 0.5rem;
    }
    .reason {
      white-space: pre-wrap;
      overflow-wrap: anywhere;
    }
    .problem {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--danger);
      border-radius: 0.5rem;
      background: var(--danger-bg);
      color: var(--danger-strong);
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem 1rem;
      align-items: center;
    }
  `,
})
export class ReportHistoryComponent {
  private readonly service = inject(MaintenanceService);
  private readonly destroyRef = inject(DestroyRef);

  readonly report = input.required<MaintenanceReport>();
  /** The account in session. */
  readonly ownId = input<string | null>(null);

  readonly open = signal(false);
  readonly loaded = signal<Loaded>({ state: 'loading' });
  readonly events = computed(() => {
    const loaded = this.loaded();
    return loaded.state === 'ready' ? loaded.events : [];
  });
  readonly label = eventLabel;
  readonly status = statusLabel;
  /** An answer for a report or a reading that is no longer the latest is dropped. */
  private generation = 0;
  private first = true;

  constructor() {
    // A move changes the state and its time: an open history reads again, one that is shut waits to be opened.
    effect(() => {
      const report = this.report();
      const marker = `${report.id}|${report.status}|${report.statusChangedAt}`;
      untracked(() => {
        if (this.first) {
          this.first = false;
          return;
        }
        if (this.open() && marker) this.load(true);
      });
    });
  }

  actor(event: HistoryEvent): string {
    return actorText(event.actorId, this.ownId(), this.report().reportedById);
  }

  problemText(): string {
    const loaded = this.loaded();
    return loaded.state === 'problem' ? maintenanceMessage(loaded.problem) : '';
  }

  toggle(): void {
    if (this.open()) {
      this.open.set(false);
      this.generation++;
      return;
    }
    this.open.set(true);
    this.load();
  }

  /** What was read stays on the screen while it is read again, so the list does not blink. */
  load(keep = false): void {
    const generation = ++this.generation;
    if (!keep || this.loaded().state !== 'ready') this.loaded.set({ state: 'loading' });
    this.service
      .history(this.report().id)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (history) => generation === this.generation && this.loaded.set({ state: 'ready', events: history.events }),
        error: (err: unknown) =>
          generation === this.generation && this.loaded.set({ state: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) }),
      });
  }
}
