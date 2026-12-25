import { ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { t } from '../../core/i18n/i18n.service';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { actorText, eventLabel, placeText, statusLabel } from './desk-format';
import { type DeskProblem, deskMessage, deskProblem } from './desk-problem';
import type { Category, ItemHistory, ItemStatus, ReceptionItem } from './lost-and-found.model';
import { LostAndFoundService } from './lost-and-found.service';

type Loaded<T> = { state: 'loading' } | { state: 'ready'; value: T } | { state: 'problem'; problem: DeskProblem };

/**
 * Every object the desk holds, with its description and who handed it in, and each object's history.
 *
 * <p>A list that could not be read is never shown as an empty one: an empty list says nothing was
 * handed in. The descriptions and e-mails live in this component's signals and go no further than
 * the screen; the cursor is held only to ask for the next page.
 */
@Component({
  selector: 'app-items-panel',
  imports: [TranslatePipe, LocalDatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="card stack" aria-labelledby="items-title">
      <div class="row-between">
        <h2 id="items-title">{{ 'Objects' | t }}</h2>
        <button type="button" class="btn btn-sm" [attr.aria-disabled]="loading()" (click)="refresh()">{{ 'Refresh' | t }}</button>
      </div>

      <div class="filters">
        <div class="field">
          <label for="items-status">{{ 'State' | t }}</label>
          <select id="items-status" (change)="setStatus($event)">
            <option value="">{{ 'Any state' | t }}</option>
            @for (status of statuses; track status) {
              <option [value]="status">{{ label(status) }}</option>
            }
          </select>
        </div>
        <div class="field">
          <label for="items-category">{{ 'Category' | t }}</label>
          <select id="items-category" (change)="setCategory($event)">
            <option value="">{{ 'Any category' | t }}</option>
            @for (category of categories(); track category.code) {
              <option [value]="category.code">{{ category.name }}</option>
            }
          </select>
        </div>
      </div>

      @if (problem(); as p) {
        <div class="problem" role="alert">
          <p>{{ message(p) }}</p>
          <button type="button" class="btn btn-sm" (click)="retry()">{{ 'Try again' | t }}</button>
        </div>
      } @else if (loading() && items().length === 0) {
        <p role="status">{{ 'Loading…' | t }}</p>
      } @else if (items().length === 0) {
        <p class="text-muted" role="status">{{ 'There are no objects with this filter.' | t }}</p>
      } @else {
        <ul class="list" [attr.aria-busy]="loading()">
          @for (item of items(); track item.id) {
            <li class="object">
              <div class="row-between">
                <strong>{{ item.categoryName }}</strong>
                <span class="badge" [class.badge-success]="item.status === 'IN_STORAGE'" [class.badge-warning]="item.status === 'RESERVED'" [class.badge-neutral]="item.status === 'DELIVERED'">{{ label(item.status) }}</span>
              </div>
              <p class="description">{{ item.description }}</p>
              <p class="text-muted meta">
                {{ place(item) }} · {{ 'found {date}' | t: { date: (item.foundAt | localDate) } }}
              </p>
              <p class="text-muted meta">
                {{ 'Handed in by {email}' | t: { email: item.handedInByEmail } }} · {{ item.handedInAt | localDate }}
                @if (item.pendingClaims > 0) {
                  · <strong>{{ 'Claims waiting: {n}' | t: { n: item.pendingClaims } }}</strong>
                }
              </p>
              <button
                type="button"
                class="btn btn-sm"
                [attr.aria-expanded]="isOpen(item.id)"
                [attr.aria-label]="historyLabel(item)"
                [attr.aria-controls]="'history-' + item.id"
                (click)="toggleHistory(item)"
              >
                {{ isOpen(item.id) ? ('Hide the history' | t) : ('See the history' | t) }}
              </button>
              @if (histories()[item.id]; as history) {
                <div class="history" [id]="'history-' + item.id">
                  @switch (history.state) {
                    @case ('loading') {
                      <p role="status">{{ 'Loading…' | t }}</p>
                    }
                    @case ('problem') {
                      <p class="problem" role="alert">{{ message(history.problem) }}</p>
                    }
                    @case ('ready') {
                      <ol>
                        @for (event of history.value.events; track event.id) {
                          <li>
                            <strong>{{ eventLabel(event.type) }}</strong>
                            <span class="text-muted"> · {{ event.at | localDate }} · {{ actor(event) }}</span>
                            @if (event.reason) {
                              <br /><span>{{ 'Reason: {reason}' | t: { reason: event.reason } }}</span>
                            }
                          </li>
                        }
                      </ol>
                    }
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
            <button type="button" class="btn" [disabled]="loading()" (click)="more()">{{ 'Show more' | t }}</button>
          </div>
        }
      }
    </section>
  `,
  styles: `
    h2,
    p {
      margin: 0;
    }
    .filters {
      display: flex;
      flex-wrap: wrap;
      gap: 0.75rem 1rem;
    }
    .filters .field {
      margin-bottom: 0;
      min-width: 12rem;
    }
    .list {
      list-style: none;
      margin: 0;
      padding: 0;
      display: grid;
      gap: 0.75rem;
    }
    .object {
      display: grid;
      gap: 0.25rem;
      justify-items: start;
      padding: 0.75rem 1rem;
      border: 1px solid var(--border);
      border-radius: 0.75rem;
    }
    .object .row-between {
      width: 100%;
    }
    .description {
      white-space: pre-wrap;
      overflow-wrap: anywhere;
    }
    .meta {
      font-size: 0.875rem;
    }
    .history ol {
      margin: 0.5rem 0 0;
      padding-left: 1.25rem;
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
export class ItemsPanelComponent {
  private readonly service = inject(LostAndFoundService);
  private readonly destroyRef = inject(DestroyRef);

  readonly categories = input<Category[]>([]);

  readonly statuses: ItemStatus[] = ['IN_STORAGE', 'RESERVED', 'DELIVERED'];
  readonly items = signal<ReceptionItem[]>([]);
  readonly nextCursor = signal<string | null>(null);
  readonly loading = signal(false);
  /** The first page could not be read: nothing to show but the problem. */
  readonly problem = signal<DeskProblem | null>(null);
  /** A later page or a refresh failed: what was read stays, and the problem sits under it. */
  readonly inlineProblem = signal<DeskProblem | null>(null);
  readonly histories = signal<Record<string, Loaded<ItemHistory>>>({});

  private status: ItemStatus | undefined;
  private categoryCode: string | undefined;
  /** Answers of a filter that was changed meanwhile are dropped. */
  private generation = 0;

  constructor() {
    this.reload();
  }

  readonly label = statusLabel;
  readonly eventLabel = eventLabel;
  readonly actor = actorText;

  place(item: ReceptionItem): string {
    return placeText(item.place);
  }

  message(problem: DeskProblem): string {
    return deskMessage(problem, 'read');
  }

  setStatus(event: Event): void {
    const value = (event.target as HTMLSelectElement).value;
    this.status = value === '' ? undefined : (value as ItemStatus);
    this.reload();
  }

  setCategory(event: Event): void {
    const value = (event.target as HTMLSelectElement).value;
    this.categoryCode = value === '' ? undefined : value;
    this.reload();
  }

  /** A filter changed: start from the first page. */
  reload(): void {
    this.items.set([]);
    this.nextCursor.set(null);
    this.histories.set({});
    this.fetch(null, true);
  }

  /**
   * Read the first page again, with the same filters, keeping what is on the screen until it
   * arrives. Asked while a read is out (a decision on a claim can land then), it runs right after,
   * so what changed is never missed.
   */
  refresh(): void {
    if (this.loading()) {
      this.refreshAgain = true;
      return;
    }
    this.fetch(null, true);
  }

  private refreshAgain = false;

  more(): void {
    if (this.loading()) return;
    this.fetch(this.nextCursor(), false);
  }

  /** Asks for exactly what failed: the same page, by the same cursor. */
  retry(): void {
    this.fetch(this.lastCursor, this.lastReplace);
  }

  private lastCursor: string | null = null;
  private lastReplace = true;

  private fetch(cursor: string | null, replace: boolean): void {
    this.lastCursor = cursor;
    this.lastReplace = replace;
    const generation = ++this.generation;
    this.loading.set(true);
    this.problem.set(null);
    this.inlineProblem.set(null);
    this.service
      .items({ status: this.status, categoryCode: this.categoryCode, cursor })
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (page) => {
          if (generation !== this.generation) return;
          this.items.update((items) => (replace ? page.items : [...items, ...page.items]));
          this.nextCursor.set(page.nextCursor);
          this.loading.set(false);
          if (replace) this.rereadHistories();
          if (this.refreshAgain) {
            this.refreshAgain = false;
            this.fetch(null, true);
          }
        },
        error: (err: unknown) => {
          if (generation !== this.generation) return;
          this.loading.set(false);
          const problem = deskProblem(err instanceof AppHttpError ? err.apiError : null);
          if (this.items().length === 0) this.problem.set(problem);
          else this.inlineProblem.set(problem);
          this.refreshAgain = false;
        },
      });
  }

  /**
   * An open history can contradict the list that just arrived (a claim was confirmed meanwhile),
   * so each open one is read again. The old one stays until the new one is in.
   */
  private rereadHistories(): void {
    // An object that is no longer in the list has no history to keep open.
    const listed = new Set(this.items().map((item) => item.id));
    this.histories.update((all) => Object.fromEntries(Object.entries(all).filter(([id]) => listed.has(id))));
    for (const id of Object.keys(this.histories())) {
      this.service.history(id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: (history) => this.histories.update((all) => (id in all ? { ...all, [id]: { state: 'ready', value: history } } : all)),
        error: (err: unknown) =>
          this.histories.update((all) =>
            id in all ? { ...all, [id]: { state: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) } } : all,
          ),
      });
    }
  }

  historyLabel(item: ReceptionItem): string {
    const object = this.nameOf(item);
    return this.isOpen(item.id) ? t('Hide the history of {object}', { object }) : t('See the history of {object}', { object });
  }

  private nameOf(item: ReceptionItem): string {
    const text = item.description.length > 40 ? `${item.description.slice(0, 40)}…` : item.description;
    return `${item.categoryName}: ${text}`;
  }

  isOpen(itemId: string): boolean {
    return !!this.histories()[itemId];
  }

  toggleHistory(item: ReceptionItem): void {
    if (this.isOpen(item.id)) {
      this.histories.update(({ [item.id]: _closed, ...rest }) => rest);
      return;
    }
    this.histories.update((all) => ({ ...all, [item.id]: { state: 'loading' } }));
    this.service.history(item.id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: (history) => this.histories.update((all) => (item.id in all ? { ...all, [item.id]: { state: 'ready', value: history } } : all)),
      error: (err: unknown) =>
        this.histories.update((all) =>
          item.id in all ? { ...all, [item.id]: { state: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) } } : all,
        ),
    });
  }
}
