import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, computed, inject, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskProblem, maintenanceMessage } from './maintenance-problem';
import { orderText, placeText, spaceOptions, statusLabel } from './maintenance-format';
import {
  type DamageCategory,
  type MaintenanceReport,
  type MapBuilding,
  type MapSpace,
  type QueueFilter,
  REPORT_STATUSES,
  type ReportStatus,
} from './maintenance.model';
import { MaintenanceService } from './maintenance.service';
import { ReportDetailComponent } from './report-detail.component';
import { ReportMovesService } from './report-moves.service';

/**
 * The reports, by state, category and place. It opens on the queue to validate (`REPORTED`, oldest first)
 * and says so.
 *
 * <p>A list that could not be read is never shown as an empty one: an empty queue says nothing is
 * waiting. The text and e-mails live in this component's signals and go no further than the screen;
 * the cursor is held only to ask for the next page, and changing a filter drops it.
 */
@Component({
  selector: 'app-maintenance-queue',
  imports: [TranslatePipe, LocalDatePipe, ReportDetailComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="card stack" aria-labelledby="queue-title">
      <div class="row-between">
        <h2 id="queue-title">{{ 'Reports' | t }}</h2>
        <button type="button" class="btn btn-sm" [attr.aria-disabled]="loading()" (click)="refresh()">{{ 'Refresh' | t }}</button>
      </div>

      <div class="filters">
        <div class="field">
          <label for="q-status">{{ 'State' | t }}</label>
          <select id="q-status" (change)="setStatus($event)">
            <option value="">{{ 'Any state' | t }}</option>
            @for (status of statuses; track status) {
              <option [value]="status" [selected]="status === filter.status">{{ label(status) }}</option>
            }
          </select>
        </div>
        <div class="field">
          <label for="q-category">{{ 'Category' | t }}</label>
          <select id="q-category" (change)="setCategory($event)">
            <option value="">{{ 'Any category' | t }}</option>
            @for (category of categories(); track category.code) {
              <option [value]="category.code">{{ category.name }}</option>
            }
          </select>
        </div>
        <div class="field">
          <label for="q-building">{{ 'Building' | t }}</label>
          <select id="q-building" (change)="setBuilding($event)" [disabled]="buildings().length === 0">
            <option value="">{{ 'Any building' | t }}</option>
            @for (building of buildings(); track building.code) {
              <option [value]="building.code">{{ building.name }}</option>
            }
          </select>
        </div>
        <div class="field">
          <label for="q-floor">{{ 'Floor' | t }}</label>
          <select id="q-floor" (change)="setFloor($event)" [disabled]="floors().length === 0" [attr.aria-describedby]="!chosenBuilding() && !placesProblem() ? 'q-floor-hint' : null">
            <option value="">{{ 'Any floor' | t }}</option>
            @for (floor of floors(); track floor.code) {
              <option [value]="floor.code">{{ floor.name }}</option>
            }
          </select>
          @if (!chosenBuilding() && !placesProblem()) {
            <small id="q-floor-hint" class="text-muted">{{ 'Choose a building first.' | t }}</small>
          }
        </div>
        <div class="field">
          <label for="q-space">{{ 'Space' | t }}</label>
          <select id="q-space" (change)="setSpace($event)" [disabled]="spacesState() !== 'ready' || spaces().length === 0" aria-describedby="q-space-hint">
            <option value="">{{ 'Any space' | t }}</option>
            @for (space of spaceChoices(); track space.code) {
              <option [value]="space.code">{{ space.text }}</option>
            }
          </select>
          <small id="q-space-hint" class="text-muted" role="status">
            @switch (spacesState()) {
              @case ('none') {
                @if (!placesProblem()) {
                  {{ 'Choose a floor first.' | t }}
                }
              }
              @case ('loading') {
                {{ 'Loading the spaces…' | t }}
              }
              @case ('failed') {
                {{ 'We could not read the spaces of this floor.' | t }}
                <button type="button" class="btn btn-sm" (click)="loadSpaces()">{{ 'Try again' | t }}</button>
              }
              @case ('ready') {
                @if (spaces().length === 0) {
                  {{ 'This floor has no spaces.' | t }}
                }
              }
            }
          </small>
        </div>
      </div>
      @if (placesProblem()) {
        <p class="text-muted places-problem" role="status">
          {{ 'The names of the places could not be read, so the place filters are off. The reports are still here.' | t }}
          <button type="button" class="btn btn-sm" (click)="retryPlaces.emit()">{{ 'Try again' | t }}</button>
        </p>
      }
      @for (notice of notices(); track notice.id) {
        <div class="notice" [class.warn]="notice.warn" role="status">
          <p><strong>{{ notice.name }}</strong>: {{ notice.text }}</p>
          <button type="button" class="btn btn-sm" (click)="moves.acknowledge(notice.id)">{{ 'Understood' | t }}</button>
        </div>
      }
      <p class="text-muted order" id="q-order">{{ order() }}</p>

      @if (problem(); as p) {
        <div class="problem" role="alert">
          <p>{{ message(p) }}</p>
          <button type="button" class="btn btn-sm" (click)="retry()">{{ 'Try again' | t }}</button>
        </div>
      } @else if (loading() && reports().length === 0) {
        <p role="status">{{ 'Loading…' | t }}</p>
      } @else if (reports().length === 0) {
        <p class="text-muted" role="status">{{ emptyText() }}</p>
      } @else {
        <ul class="list" [attr.aria-busy]="loading()" aria-describedby="q-order">
          @for (report of reports(); track report.id) {
            <li class="report">
              <div class="row-between">
                <strong>{{ report.categoryName }}</strong>
                <span class="badge" [class.badge-warning]="report.status === 'REPORTED'" [class.badge-success]="report.status === 'RESOLVED'">{{ label(report.status) }}</span>
              </div>
              <p class="text-muted meta">{{ place(report) }}</p>
              <p class="text-muted meta">
                {{ report.reportedAt | localDate }} · {{ 'People affected: {n}' | t: { n: report.affectedCount } }}
              </p>
              <button
                type="button"
                class="btn btn-sm"
                [attr.data-open]="report.id"
                [attr.aria-label]="openLabel(report)"
                [attr.aria-expanded]="openId() === report.id"
                [attr.aria-controls]="'detail-' + report.id"
                (click)="toggle(report)"
              >
                {{ openId() === report.id ? ('Close the report' | t) : ('Open the report' | t) }}
              </button>
              @if (openId() === report.id) {
                <div class="inline-detail" [id]="'detail-' + report.id">
                  <app-report-detail [reportId]="report.id" (closed)="close()" />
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
    .report {
      display: grid;
      gap: 0.25rem;
      justify-items: start;
      padding: 0.75rem 1rem;
      border: 1px solid var(--border);
      border-radius: 0.75rem;
    }
    .report .row-between,
    .inline-detail {
      width: 100%;
    }
    .places-problem {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem 1rem;
      align-items: center;
    }
    .meta {
      font-size: 0.875rem;
    }
    .notice {
      padding: 0.5rem 0.75rem;
      border: 1px solid var(--border);
      border-radius: 0.5rem;
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem 1rem;
      align-items: center;
    }
    .notice.warn {
      border-color: var(--danger);
      background: var(--danger-bg);
      color: var(--danger-strong);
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
export class MaintenanceQueueComponent {
  private readonly service = inject(MaintenanceService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);
  protected readonly moves = inject(ReportMovesService);

  readonly categories = input<DamageCategory[]>([]);
  readonly buildings = input<MapBuilding[]>([]);
  readonly placesProblem = input(false);
  /** Asks the page to read the names of the places again. */
  readonly retryPlaces = output<void>();

  readonly statuses: ReportStatus[] = REPORT_STATUSES;
  readonly reports = signal<MaintenanceReport[]>([]);
  readonly nextCursor = signal<string | null>(null);
  readonly loading = signal(false);
  /** The first page could not be read: nothing to show but the problem. */
  readonly problem = signal<DeskProblem | null>(null);
  /** A later page or a refresh failed: what was read stays, and the problem sits under it. */
  readonly inlineProblem = signal<DeskProblem | null>(null);
  readonly openId = signal<string | null>(null);
  /** What a move left unsaid for a report whose detail is not open: the move went on without the detail. */
  readonly notices = computed(() => this.moves.notices().filter((n) => n.id !== this.openId()));
  readonly floors = signal<{ code: string; name: string }[]>([]);
  readonly spaces = signal<MapSpace[]>([]);
  readonly spaceChoices = computed(() => spaceOptions(this.spaces()));
  /** Where the spaces of the chosen floor stand: not chosen yet, being read, not read, or read. */
  readonly spacesState = signal<'none' | 'loading' | 'failed' | 'ready'>('none');
  readonly chosenBuilding = signal(false);
  readonly order = signal(orderText('REPORTED'));

  /** It opens on the queue to validate. */
  filter: QueueFilter = { status: 'REPORTED' };
  /** Answers of a filter that was changed meanwhile are dropped. */
  private generation = 0;
  /** Same for the spaces: the answer of a floor that is no longer the chosen one is dropped. */
  private spacesGeneration = 0;
  private lastCursor: string | null = null;
  private lastReplace = true;
  /** The row that opened the detail, so closing it gives the focus back. */
  private opener: string | null = null;

  constructor() {
    this.moves.forgetNotices();
    // A move was made (or the report was read again after one): its row says the new state, even when it no
    // longer fits the filter, until the list is refreshed. So the person sees what they did.
    this.moves.changes.pipe(takeUntilDestroyed()).subscribe((report) => this.reports.update((all) => all.map((r) => (r.id === report.id ? report : r))));
    this.reload();
  }

  readonly label = statusLabel;
  readonly place = (report: MaintenanceReport) => placeText(report.place);

  message(problem: DeskProblem): string {
    return maintenanceMessage(problem);
  }

  emptyText(): string {
    return this.filter.status === 'REPORTED' && !this.filter.categoryCode && !this.filter.buildingCode
      ? t('Nothing is waiting for validation.')
      : t('There are no reports with this filter.');
  }

  openLabel(report: MaintenanceReport): string {
    if (this.openId() === report.id) {
      return t('Close the report of {category} in {place}', { category: report.categoryName, place: placeText(report.place) });
    }
    return t('Open the report of {category} in {place}', { category: report.categoryName, place: placeText(report.place) });
  }

  setStatus(event: Event): void {
    const value = (event.target as HTMLSelectElement).value;
    this.filter = { ...this.filter, status: value === '' ? undefined : (value as ReportStatus) };
    this.order.set(orderText(this.filter.status));
    this.reload();
  }

  setCategory(event: Event): void {
    const value = (event.target as HTMLSelectElement).value;
    this.filter = { ...this.filter, categoryCode: value === '' ? undefined : value };
    this.reload();
  }

  /** The floor needs the building and the space needs the floor, as the contract says. */
  setBuilding(event: Event): void {
    const code = (event.target as HTMLSelectElement).value;
    const building = this.buildings().find((b) => b.code === code);
    this.floors.set(building?.floors ?? []);
    this.chosenBuilding.set(code !== '');
    this.clearSpaces();
    this.filter = { ...this.filter, buildingCode: code || undefined, floorCode: undefined, spaceCode: undefined };
    this.reload();
  }

  setFloor(event: Event): void {
    const code = (event.target as HTMLSelectElement).value;
    this.filter = { ...this.filter, floorCode: code || undefined, spaceCode: undefined };
    this.clearSpaces();
    this.loadSpaces();
    this.reload();
  }

  /** Reads the spaces of the chosen floor; also what "Try again" does when that failed. */
  loadSpaces(): void {
    const { buildingCode, floorCode } = this.filter;
    if (!buildingCode || !floorCode) return;
    const generation = ++this.spacesGeneration;
    this.spaces.set([]);
    this.spacesState.set('loading');
    this.service
      .spaces(buildingCode, floorCode)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        // A floor code alone is not enough to tell the floor: most buildings have a P1.
        next: (spaces) => {
          if (generation !== this.spacesGeneration) return;
          this.spaces.set(spaces);
          this.spacesState.set('ready');
        },
        error: () => {
          if (generation !== this.spacesGeneration) return;
          this.spacesState.set('failed');
        },
      });
  }

  private clearSpaces(): void {
    this.spacesGeneration++;
    this.spaces.set([]);
    this.spacesState.set('none');
    this.filter = { ...this.filter, spaceCode: undefined };
  }

  setSpace(event: Event): void {
    const code = (event.target as HTMLSelectElement).value;
    this.filter = { ...this.filter, spaceCode: code || undefined };
    this.reload();
  }

  /** A filter changed: start from the first page, and forget the cursor. */
  reload(): void {
    this.openId.set(null);
    this.opener = null;
    this.reports.set([]);
    this.nextCursor.set(null);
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

  /** Asks for exactly what failed: the same page, by the same cursor. */
  retry(): void {
    this.fetch(this.lastCursor, this.lastReplace);
  }

  /** One report open at a time, inside its own row; the same button closes it. */
  toggle(report: MaintenanceReport): void {
    if (this.openId() === report.id) {
      this.openId.set(null);
      this.opener = null;
      return;
    }
    this.opener = report.id;
    this.openId.set(report.id);
  }

  /** Closed from inside the detail: the focus goes back to the row's button. */
  close(): void {
    const opener = this.opener;
    this.openId.set(null);
    this.opener = null;
    if (!opener) return;
    queueMicrotask(() =>
      setTimeout(() => this.host.nativeElement.querySelector<HTMLButtonElement>(`button[data-open="${CSS.escape(opener)}"]`)?.focus()),
    );
  }

  private fetch(cursor: string | null, replace: boolean): void {
    this.lastCursor = cursor;
    this.lastReplace = replace;
    const generation = ++this.generation;
    this.loading.set(true);
    this.problem.set(null);
    this.inlineProblem.set(null);
    this.service
      .queue(this.filter, cursor)
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (page) => {
          if (generation !== this.generation) return;
          this.reports.update((all) => (replace ? page.items : [...all, ...page.items]));
          // A refresh can bring a list the open report is no longer in (it moved on): its detail goes.
          const open = this.openId();
          if (open && !this.reports().some((r) => r.id === open)) {
            this.openId.set(null);
            this.opener = null;
          }
          this.nextCursor.set(page.nextCursor);
          this.loading.set(false);
        },
        error: (err: unknown) => {
          if (generation !== this.generation) return;
          this.loading.set(false);
          const problem = deskProblem(err instanceof AppHttpError ? err.apiError : null);
          if (this.reports().length === 0) this.problem.set(problem);
          else this.inlineProblem.set(problem);
        },
      });
  }
}
