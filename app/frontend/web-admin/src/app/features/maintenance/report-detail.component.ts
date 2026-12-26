import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, computed, effect, inject, input, output, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AppHttpError } from '../../core/http/api-http-error';
import { TokenStore } from '../../core/auth/token.store';
import { LocalDatePipe } from '../../core/i18n/local-date.pipe';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { type DeskProblem, deskProblem, maintenanceMessage } from './maintenance-problem';
import { ReportHistoryComponent } from './report-history.component';
import { ReportMovesComponent } from './report-moves.component';
import { ReportMovesService } from './report-moves.service';
import type { MaintenanceReport } from './maintenance.model';
import { MaintenanceService } from './maintenance.service';

type Loaded = { state: 'loading' } | { state: 'ready'; report: MaintenanceReport } | { state: 'problem'; problem: DeskProblem };

/**
 * One report, read again from the API when it is opened so the person sees where it stands now and not
 * where the list last saw it. The text and the e-mail live in this component's signal and go no further
 * than the screen. Nothing here moves the report: that is the next part of the desk.
 */
@Component({
  selector: 'app-report-detail',
  imports: [TranslatePipe, LocalDatePipe, ReportMovesComponent, ReportHistoryComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="card stack" aria-labelledby="detail-title">
      <div class="row-between">
        <h2 id="detail-title" #heading tabindex="-1">{{ 'The report' | t }}</h2>
        <button type="button" class="btn btn-sm" (click)="closed.emit()">{{ 'Close the report' | t }}</button>
      </div>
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
          @if (report(); as r) {
            <p class="text">{{ r.description }}</p>
            <dl>
              <dt>{{ 'Sent by' | t }}</dt>
              <dd>{{ r.reportedByEmail }}</dd>
              <dt>{{ 'Sent on' | t }}</dt>
              <dd>{{ r.reportedAt | localDate }}</dd>
              <dt>{{ 'Last change' | t }}</dt>
              <dd>{{ r.statusChangedAt | localDate }}</dd>
              <dt>{{ 'People affected' | t }}</dt>
              <dd>{{ r.affectedCount }}</dd>
              @if (r.dismissalReason) {
                <dt>{{ 'Reason it was dismissed' | t }}</dt>
                <dd class="text">{{ r.dismissalReason }}</dd>
              }
            </dl>
            <app-report-history [report]="r" [ownId]="ownId()" />
            <app-report-moves [report]="r" [own]="r.reportedById === ownId()" />
          }
        }
      }
    </section>
  `,
  styles: `
    :host {
      display: block;
      width: 100%;
    }
    h2,
    p {
      margin: 0;
    }
    .text {
      white-space: pre-wrap;
      overflow-wrap: anywhere;
    }
    dl {
      display: grid;
      grid-template-columns: max-content 1fr;
      gap: 0.25rem 1rem;
      margin: 0;
    }
    dd {
      margin: 0;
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
export class ReportDetailComponent {
  private readonly service = inject(MaintenanceService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly heading = viewChild<ElementRef<HTMLElement>>('heading');

  readonly reportId = input.required<string>();
  readonly closed = output<void>();

  readonly loaded = signal<Loaded>({ state: 'loading' });
  /** The account in session: its own report cannot be validated or dismissed by it. */
  private readonly tokens = inject(TokenStore);
  readonly ownId = computed(() => this.tokens.decoded()?.claims.sub ?? null);

  /** An answer for a report that was closed or replaced by another meanwhile is dropped. */
  private generation = 0;

  constructor() {
    // A move (or a second read after one) of this report, made from here or while this was closed.
    inject(ReportMovesService)
      .changes.pipe(takeUntilDestroyed())
      .subscribe((report) => {
        if (report.id === this.reportId() && this.loaded().state === 'ready') this.loaded.set({ state: 'ready', report });
      });
    effect(() => {
      this.reportId();
      this.load();
      // The person asked for this report: they land on it.
      queueMicrotask(() => setTimeout(() => this.heading()?.nativeElement.focus()));
    });
  }

  report(): MaintenanceReport | null {
    const loaded = this.loaded();
    return loaded.state === 'ready' ? loaded.report : null;
  }

  problemText(): string {
    const loaded = this.loaded();
    return loaded.state === 'problem' ? maintenanceMessage(loaded.problem) : '';
  }

  load(): void {
    const generation = ++this.generation;
    this.loaded.set({ state: 'loading' });
    this.service
      .report(this.reportId())
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe({
        next: (report) => generation === this.generation && this.loaded.set({ state: 'ready', report }),
        error: (err: unknown) =>
          generation === this.generation &&
          this.loaded.set({ state: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) }),
      });
  }
}
