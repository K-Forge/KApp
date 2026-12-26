import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { t } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskProblem, maintenanceMessage } from './maintenance-problem';
import { orderText, placeText, statusLabel } from './maintenance-format';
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
          <select id="q-floor" (change)="setFloor($event)" [disabled]="floors().length === 0" [attr.aria-describedby]="floors().length === 0 ? 'q-floor-hint' : null">
            <option value="">{{ 'Any floor' | t }}</option>
            @for (floor of floors(); track floor.code) {
              <option [value]="floor.code">{{ floor.name }}</option>
            }
          </select>
          @if (floors().length === 0) {
            <small id="q-floor-hint" class="text-muted">{{ 'Choose a building first.' | t }}</small>
          }
        </div>
        <div class="field">
          <label for="q-space">{{ 'Space' | t }}</label>
          <select id="q-space" (change)="setSpace($event)" [disabled]="spaces().length === 0" [attr.aria-describedby]="spaces().length === 0 ? 'q-space-hint' : null">
            <option value="">{{ 'Any space' | t }}</option>
            @for (space of spaces(); track space.code) {
              <option [value]="space.code">{{ space.name }}</option>
            }
          </select>
          @if (spaces().length === 0) {
            <small id="q-space-hint" class="text-muted">{{ 'Choose a floor first.' | t }}</small>
          }
        </div>
      </div>
      @if (placesProblem()) {
        <p class="text-muted" role="status">{{ 'The names of the places could not be read, so the place filters are off. The reports are still here.' | t }}</p>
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
                [attr.aria-label]="openLabel(report)"
                [attr.aria-pressed]="openId() === report.id"
                (click)="open(report)"
              >
                {{ 'Open the report' | t }}
              </button>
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

    @if (openId(); as id) {
      <app-report-detail [reportId]="id" (closed)="close()" />
    }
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
    .report .row-between {
      width: 100%;
    }
    .meta {
      font-size: 0.875rem;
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

  readonly categories = input<DamageCategory[]>([]);
  readonly buildings = input<MapBuilding[]>([]);
  readonly placesProblem = input(false);

  readonly statuses: ReportStatus[] = REPORT_STATUSES;
  readonly reports = signal<MaintenanceReport[]>([]);
  readonly nextCursor = signal<string | null>(null);
  readonly loading = signal(false);
  /** The first page could not be read: nothing to show but the problem. */
  readonly problem = signal<DeskProblem | null>(null);
  /** A later page or a refresh failed: what was read stays, and the problem sits under it. */
  readonly inlineProblem = signal<DeskProblem | null>(null);
  readonly openId = signal<string | null>(null);
  readonly floors = signal<{ code: string; name: string }[]>([]);
  readonly spaces = signal<MapSpace[]>([]);
  readonly order = signal(orderText('REPORTED'));

  /** It opens on the queue to validate. */
  filter: QueueFilter = { status: 'REPORTED' };
  /** Answers of a filter that was changed meanwhile are dropped. */
  private generation = 0;
  private lastCursor: string | null = null;
  private lastReplace = true;
  /** The row that opened the detail, so closing it gives the focus back. */
  private opener: string | null = null;

  constructor() {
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
    this.spaces.set([]);
    this.filter = { ...this.filter, buildingCode: code || undefined, floorCode: undefined, spaceCode: undefined };
    this.reload();
  }

  setFloor(event: Event): void {
    const code = (event.target as HTMLSelectElement).value;
    this.spaces.set([]);
    this.filter = { ...this.filter, floorCode: code || undefined, spaceCode: undefined };
    if (code && this.filter.buildingCode) {
      this.service
        .spaces(this.filter.buildingCode, code)
        .pipe(takeUntilDestroyed(this.destroyRef))
        .subscribe({
          // The spaces of a floor that is no longer the chosen one are not shown.
          next: (spaces) => this.filter.floorCode === code && this.spaces.set(spaces),
          error: () => this.spaces.set([]),
        });
    }
    this.reload();
  }

  setSpace(event: Event): void {
    const code = (event.target as HTMLSelectElement).value;
    this.filter = { ...this.filter, spaceCode: code || undefined };
    this.reload();
  }

  /** A filter changed: start from the first page, and forget the cursor. */
  reload(): void {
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

  open(report: MaintenanceReport): void {
    this.opener = report.id;
    this.openId.set(report.id);
  }

  close(): void {
    const opener = this.opener;
    this.openId.set(null);
    this.opener = null;
    // Back to the row that opened it.
    queueMicrotask(() =>
      setTimeout(() => {
        const buttons = Array.from(this.host.nativeElement.querySelectorAll<HTMLButtonElement>('.report .btn'));
        const index = this.reports().findIndex((r) => r.id === opener);
        buttons[index]?.focus();
      }),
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
