import { ChangeDetectionStrategy, Component, computed, input, output, signal } from '@angular/core';
import { label, type DraftSpace } from './floor-draft';
import { TranslatePipe } from '../../../core/i18n/translate.pipe';

/**
 * "Ubicar salones": the rooms of this floor that still have no place, and the one thing to do with
 * each - pick it, then tap on the plan the unidentified space it is.
 *
 * <p>Meant for somebody walking a corridor with a phone in one hand: the buttons are big, the
 * list can be narrowed by typing the number on the door, what is left is always in view, and the
 * last match is one tap from being undone.
 */
@Component({
  selector: 'app-place-rooms-panel',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="stack place">
      <p class="left" aria-live="polite">
        <strong>{{ 'Rooms left to place: {count}' | t: { count: rooms().length } }}</strong>
        <span class="text-muted">{{ 'Unidentified spaces on the plan: {count}' | t: { count: takeable() } }}</span>
      </p>

      @if (picked(); as room) {
        <p class="picked" role="status">
          {{ 'Placing {value}: tap its place on the plan, marked with a dashed line.' | t: { value: label(room) } }}
          <button type="button" class="btn" (click)="pick.emit(room.key)">{{ 'Choose another' | t }}</button>
        </p>
      }

      @if (rooms().length) {
        <div class="field">
          <label for="p-find">{{ 'Find a room' | t }}</label>
          <input id="p-find" type="search" inputmode="search" autocomplete="off" [value]="query()" (input)="query.set(value($event))" />
        </div>
        <ul class="rooms" [attr.aria-label]="'Rooms left to place' | t">
          @for (room of shown(); track room.key) {
            <li>
              <button type="button" class="room-item" [class.selected]="room.key === pickedKey()" [attr.aria-pressed]="room.key === pickedKey()" (click)="pick.emit(room.key)">
                <span class="room-label">{{ label(room) }}</span>
                @if (room.doorCode && room.name !== room.doorCode) {
                  <span class="text-faint">{{ room.name }}</span>
                }
              </button>
            </li>
          } @empty {
            <li class="text-muted">{{ 'No room matches that.' | t }}</li>
          }
        </ul>
      } @else {
        <p class="text-muted">{{ 'Every room of this floor has a place.' | t }}</p>
      }

      <div class="actions">
        <button type="button" class="btn" [disabled]="!canUndo()" (click)="undo.emit()">↶ {{ 'Undo' | t }}</button>
        <button type="button" class="btn btn-primary" [disabled]="!canSave()" (click)="save.emit()">{{ saving() ? ('Saving…' | t) : ('Save floor' | t) }}</button>
        <button type="button" class="btn" (click)="done.emit()">{{ 'Done' | t }}</button>
      </div>
    </div>
  `,
  styles: [
    `
      .left {
        margin: 0;
        display: flex;
        flex-direction: column;
        gap: 0.125rem;
      }
      .picked {
        margin: 0;
        padding: 0.625rem;
        border: 1px solid var(--primary);
        border-radius: var(--radius-sm);
        background: var(--primary-bg);
        display: flex;
        flex-direction: column;
        gap: 0.5rem;
      }
      .rooms {
        list-style: none;
        margin: 0;
        padding: 0;
        display: flex;
        flex-direction: column;
        gap: 0.375rem;
        max-height: 20rem;
        overflow-y: auto;
      }
      .room-item {
        width: 100%;
        min-height: 3rem;
        display: flex;
        align-items: baseline;
        gap: 0.5rem;
        text-align: left;
        padding: 0.625rem 0.75rem;
        font-size: 1rem;
        border: 1px solid var(--border);
        border-radius: var(--radius-sm);
        background: var(--bg-elevated);
        color: var(--text);
      }
      .room-item.selected {
        border-color: var(--primary);
        box-shadow: inset 0 0 0 2px var(--primary);
      }
      .room-label {
        font-weight: 600;
      }
      .actions {
        display: grid;
        grid-template-columns: repeat(3, minmax(0, 1fr));
        gap: 0.5rem;
        position: sticky;
        bottom: 0;
        padding: 0.5rem 0;
        background: var(--bg-elevated);
      }
      .actions .btn,
      .picked .btn {
        min-height: 3rem;
        font-size: 1rem;
      }
      /* Under 16px iOS zooms the whole page when the field is focused. */
      input[type='search'] {
        font-size: 16px;
        min-height: 2.75rem;
      }
    `,
  ],
})
export class PlaceRoomsPanelComponent {
  /** The rooms of the floor with no place yet, in the order they are listed. */
  readonly rooms = input.required<DraftSpace[]>();
  readonly pickedKey = input<string | null>(null);
  /** How many unidentified spaces are still drawn on the plan. */
  readonly takeable = input(0);
  readonly canUndo = input(false);
  readonly canSave = input(false);
  readonly saving = input(false);

  readonly pick = output<string>();
  readonly undo = output<void>();
  readonly save = output<void>();
  readonly done = output<void>();

  protected readonly query = signal('');
  protected readonly label = label;

  protected readonly picked = computed(() => this.rooms().find((r) => r.key === this.pickedKey()) ?? null);

  protected readonly shown = computed(() => {
    const words = this.query().trim().toLowerCase().split(/\s+/).filter(Boolean);
    if (!words.length) return this.rooms();
    return this.rooms().filter((r) => {
      const text = [r.code, r.doorCode ?? '', r.name, ...r.aliases].join(' ').toLowerCase();
      return words.every((w) => text.includes(w));
    });
  });

  protected value(event: Event): string {
    return (event.target as HTMLInputElement).value;
  }
}
