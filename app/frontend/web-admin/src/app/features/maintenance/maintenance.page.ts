import { ChangeDetectionStrategy, Component, ElementRef, inject, signal, viewChild } from '@angular/core';
import { AppHttpError } from '../../core/http/api-http-error';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { PageIntroComponent } from '../../shared/ui/page-intro/page-intro.component';
import { MaintenanceQueueComponent } from './maintenance-queue.component';
import { type DeskProblem, deskProblem, maintenanceMessage } from './maintenance-problem';
import type { DamageCategory, MapBuilding } from './maintenance.model';
import { MaintenanceService } from './maintenance.service';

type Phase = { name: 'loading' } | { name: 'ready' } | { name: 'problem'; problem: DeskProblem };

/**
 * Maintenance's desk for damage reports (the queue and one report, read only for now).
 *
 * <p>The page always answers with words: while it loads, when the service is not there, and when it
 * fails. It never shows an empty queue in place of any of them, because an empty queue would say that
 * nothing has been reported.
 *
 * <p>The service is off on the development server and the portal is deployed from `develop`, so "not
 * available yet" is a normal state of this page and not an error. The categories are the lightest call
 * the service answers, so they are the probe; the names of buildings, floors and spaces come from the
 * map, and when the map is the one that fails the reports are still shown.
 */
@Component({
  selector: 'app-maintenance-page',
  imports: [TranslatePipe, PageIntroComponent, MaintenanceQueueComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="stack">
      <app-page-intro
        [title]="'Damage reports' | t"
        [what]="'The reports of damage the community sent, with the text and who sent each one, so maintenance can see what is waiting.' | t"
        [can]="[]"
        [note]="'Texts and e-mails are shown here only: they are not kept after you leave this page.' | t"
      />

      @switch (phase().name) {
        @case ('loading') {
          <p class="card" role="status">{{ 'Looking for the damage reports service…' | t }}</p>
        }
        @case ('problem') {
          <div class="card stack problem" role="alert">
            <h2 #heading tabindex="-1">{{ headline() | t }}</h2>
            <p>{{ message() }}</p>
            @if (canRetry()) {
              <div>
                <button type="button" class="btn" (click)="load()">{{ 'Check again' | t }}</button>
              </div>
            }
          </div>
        }
        @case ('ready') {
          <app-maintenance-queue [categories]="categories()" [buildings]="buildings()" [placesProblem]="placesProblem()" (retryPlaces)="loadPlaces()" />
        }
      }
    </div>
  `,
  styles: `
    .problem {
      border-color: var(--danger);
      background: var(--danger-bg);
      color: var(--danger-strong);
    }
    .problem h2 {
      margin: 0;
      font-size: 1.1rem;
    }
    .problem p {
      margin: 0;
    }
  `,
})
export class MaintenancePage {
  private readonly service = inject(MaintenanceService);
  private readonly heading = viewChild<ElementRef<HTMLElement>>('heading');

  readonly phase = signal<Phase>({ name: 'loading' });
  readonly categories = signal<DamageCategory[]>([]);
  readonly buildings = signal<MapBuilding[]>([]);
  readonly placesProblem = signal(false);

  constructor() {
    this.load();
  }

  load(): void {
    this.phase.set({ name: 'loading' });
    this.service.categories().subscribe({
      next: (answer) => {
        this.categories.set(answer.items);
        this.phase.set({ name: 'ready' });
        this.loadPlaces();
      },
      error: (err: unknown) => {
        this.phase.set({ name: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) });
        // A person who just pressed a button needs to land on what happened, not stay on the button.
        queueMicrotask(() => setTimeout(() => this.heading()?.nativeElement.focus()));
      },
    });
  }

  /** The map names the places. If it cannot, the filters by place are off and the reports are not held back. */
  loadPlaces(): void {
    this.placesProblem.set(false);
    this.service.buildings().subscribe({
      next: (buildings) => this.buildings.set(buildings),
      error: () => this.placesProblem.set(true),
    });
  }

  private problem(): DeskProblem | null {
    const phase = this.phase();
    return phase.name === 'problem' ? phase.problem : null;
  }

  headline(): string {
    switch (this.problem()?.kind) {
      case 'unavailable':
        return /* i18n */ 'Damage reports are not available yet';
      case 'forbidden':
        return /* i18n */ 'This account may not open the damage reports';
      case 'offline':
        return /* i18n */ 'No connection';
      default:
        return /* i18n */ 'We could not read the damage reports';
    }
  }

  message(): string {
    const problem = this.problem();
    return problem ? maintenanceMessage(problem) : '';
  }

  /** Not for an account the server refuses: asking again would not change the answer. */
  canRetry(): boolean {
    const kind = this.problem()?.kind;
    return kind !== 'forbidden' && kind !== 'signedOut';
  }
}
