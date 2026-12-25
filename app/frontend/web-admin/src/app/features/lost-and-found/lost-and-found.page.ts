import { ChangeDetectionStrategy, Component, ElementRef, inject, signal, viewChild } from '@angular/core';
import { AppHttpError } from '../../core/http/api-http-error';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { PageIntroComponent } from '../../shared/ui/page-intro/page-intro.component';
import { type DeskProblem, deskMessage, deskProblem } from './desk-problem';
import { ClaimsPanelComponent } from './claims-panel.component';
import { HandInCodeComponent } from './handin-code.component';
import { ItemsPanelComponent } from './items-panel.component';
import type { Category } from './lost-and-found.model';
import { LostAndFoundService } from './lost-and-found.service';

type Phase = { name: 'loading' } | { name: 'ready' } | { name: 'problem'; problem: DeskProblem };

/**
 * Reception's desk for lost objects.
 *
 * <p>Somebody is standing at the counter, so the page always answers with words: while it loads, when
 * the service is not there, and when it fails. It never shows an empty list in place of any of
 * them, because an empty list would say that nothing was handed in.
 *
 * <p>The service is off on the development server and the portal is deployed from `develop`, so
 * "not available yet" is a normal state of this page and not an error. It needs no setting: the
 * answer of the first request decides.
 */
@Component({
  selector: 'app-lost-and-found-page',
  imports: [TranslatePipe, PageIntroComponent, HandInCodeComponent, ClaimsPanelComponent, ItemsPanelComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="stack">
      <app-page-intro
        [title]="'Lost and found' | t"
        [what]="'The desk for objects handed in at Reception: codes for finders, the claims on them, and deliveries.' | t"
        [can]="[]"
        [note]="'Descriptions and e-mails are shown here only: they are not kept after you leave this page.' | t"
      />

      @switch (phase().name) {
        @case ('loading') {
          <p class="card" role="status">{{ 'Looking for the lost-and-found service…' | t }}</p>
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
          <app-handin-code />
          <div class="toolbar">
            <button type="button" class="btn btn-primary" (click)="claims()?.showDeliveries()">{{ 'Deliver an object' | t }}</button>
          </div>
          <app-claims-panel (decided)="items()?.refresh()" />
          <app-items-panel [categories]="categories()" />
        }
      }
    </div>
  `,
  styles: `
    .toolbar {
      display: flex;
    }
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
export class LostAndFoundPage {
  private readonly service = inject(LostAndFoundService);
  private readonly items = viewChild(ItemsPanelComponent);
  readonly claims = viewChild(ClaimsPanelComponent);
  private readonly heading = viewChild<ElementRef<HTMLElement>>('heading');

  readonly phase = signal<Phase>({ name: 'loading' });
  readonly categories = signal<Category[]>([]);

  constructor() {
    this.load();
  }

  /** The categories are the lightest call this desk may make, and the filters will need them: it is the probe. */
  load(): void {
    this.phase.set({ name: 'loading' });
    this.service.categories().subscribe({
      next: (answer) => {
        this.categories.set(answer.items);
        this.phase.set({ name: 'ready' });
      },
      error: (err: unknown) => {
        this.phase.set({ name: 'problem', problem: deskProblem(err instanceof AppHttpError ? err.apiError : null) });
        // A person who just pressed a button needs to land on what happened, not stay on the button.
        queueMicrotask(() => setTimeout(() => this.heading()?.nativeElement.focus()));
      },
    });
  }

  private problem(): DeskProblem | null {
    const phase = this.phase();
    return phase.name === 'problem' ? phase.problem : null;
  }

  headline(): string {
    switch (this.problem()?.kind) {
      case 'unavailable':
        return /* i18n */ 'Lost and found is not available yet';
      case 'forbidden':
        return /* i18n */ 'This account may not open lost and found';
      case 'offline':
        return /* i18n */ 'No connection';
      default:
        return /* i18n */ 'We could not read lost and found';
    }
  }

  message(): string {
    const problem = this.problem();
    return problem ? deskMessage(problem, 'read') : '';
  }

  /** Not for an account the server refuses: asking again would not change the answer. */
  canRetry(): boolean {
    const kind = this.problem()?.kind;
    return kind !== 'forbidden' && kind !== 'signedOut';
  }
}
