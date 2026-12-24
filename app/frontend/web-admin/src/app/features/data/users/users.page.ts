import { PageIntroComponent } from '../../../shared/ui/page-intro/page-intro.component';
import { ChangeDetectionStrategy, Component, ElementRef, ViewChild, computed, effect, inject, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule, Validators } from '@angular/forms';
import { concatMap, from, map, of, toArray, catchError, type Observable } from 'rxjs';
import { AppHttpError } from '../../../core/http/api-http-error';
import type { ApiError } from '../../../core/http/api-error.model';
import type { PageResponse } from '../../../core/http/page-response.model';
import { TokenStore } from '../../../core/auth/token.store';
import { ApiErrorBannerComponent } from '../../../shared/ui/api-error-banner/api-error-banner.component';
import { DataTableComponent } from '../../../shared/ui/data-table/data-table.component';
import { JsonViewComponent } from '../../../shared/ui/json-view/json-view.component';
import { ModalComponent } from '../../../shared/ui/modal/modal.component';
import type { DirectoryEntry, DirectoryRole } from './user.model';
import { UsersService } from './users.service';
import { TranslatePipe } from '../../../core/i18n/translate.pipe';
import { locale, t } from '../../../core/i18n/i18n.service';
import { NgTemplateOutlet, formatDate } from '@angular/common';
import { LocalDatePipe } from '../../../core/i18n/local-date.pipe';
import { CopyButtonComponent } from '../../../shared/ui/copy-button/copy-button.component';
import { ACCOUNT_ROLES, AccountsService, type AccountRole, type TemporaryPassword } from './accounts.service';
import { MicrosoftSignInService } from '../../../core/auth/microsoft-sign-in.service';
import { PORTAL_PERMISSIONS } from '../../../core/auth/permissions';
import { PERMISSION_META, PROFILE_META, permissionRoles, permissionsOf, profileOf, roleName, shortEmail, type RoleMeta } from './role-meta';

/** The permissions an administrator grants here, and what each opens in the portal today. */
const PERMISSION_CHOICES = [
  { role: 'ROLE_ADMIN', name: /* i18n */ 'Administration', opens: /* i18n */ 'everything in this portal' },
  { role: 'ROLE_RECEPTION', name: /* i18n */ 'Reception', opens: /* i18n */ 'visitor passes' },
  { role: 'ROLE_MAINTENANCE', name: /* i18n */ 'Maintenance', opens: /* i18n */ 'nothing yet: its screens come with damage reports' },
  { role: 'ROLE_MODERATION', name: /* i18n */ 'Moderation', opens: /* i18n */ 'nothing yet: its screens come with the community features' },
  { role: 'ROLE_WELLBEING', name: /* i18n */ 'Bienestar', opens: /* i18n */ 'nothing yet: its screens come with events and clubs' },
];

const PAGE_SIZE = 20;

/** What the confirmation dialog asks, and what it does on yes. */
interface Confirmation {
  title: string;
  body: string;
  action: string;
  danger: boolean;
  run: () => void;
}

/** The outcome of a bulk action, said once it is done. */
interface BulkOutcome {
  done: number;
  skipped: number;
  failed: number;
}

type BulkKind = 'profile' | 'grant' | 'revoke' | 'deactivate' | 'delete';

/**
 * Everyone with a KApp account (#245).
 *
 * <ul>
 *   <li>The profile role and the permissions are two columns, each a translated chip with an icon.</li>
 *   <li>The address shows its local part; hovering, focusing or clicking it gives the whole of it.</li>
 *   <li>A row opens a side panel that holds every action on the account. The rows hold none.</li>
 *   <li>Several rows can be selected for one action at once. The signed-in administrator is never
 *       among them.</li>
 * </ul>
 */
@Component({
  selector: 'app-users-page',
  imports: [NgTemplateOutlet, TranslatePipe, LocalDatePipe, ReactiveFormsModule, CopyButtonComponent, DataTableComponent, ApiErrorBannerComponent, ModalComponent, JsonViewComponent, PageIntroComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <ng-template #iconTpl let-path>
      <svg class="chip-icon" viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path [attr.d]="path" /></svg>
    </ng-template>

    <div class="stack">
      <app-page-intro
        [title]="'Users' | t"
        [what]="'Everyone with a KApp account.' | t"
        [can]="can()"
        [note]="note()"
      />

      @if (issued(); as given) {
        <div class="card issued" role="status">
          <p class="issued-head">{{ given.created ? ('Account created for {name}' | t: { name: given.name }) : ('New temporary password for {name}' | t: { name: given.name }) }}</p>
          <p class="text-muted issued-email mono">{{ given.password.email }}</p>
          <p class="issued-code mono">{{ given.password.temporaryPassword }}</p>
          <p class="text-muted issued-when">
            {{ 'Temporary: it works until {date}, and the first time it asks for a password of their own.' | t: { date: (given.password.expiresAt | localDate) } }}
          </p>
          <div class="row spread">
            <app-copy-button [text]="message()" [primary]="true" [label]="'Copy the message for {name}' | t: { name: given.name }" />
            <app-copy-button [text]="given.password.temporaryPassword" [label]="'Copy only the password' | t" />
            <button type="button" class="btn btn-sm" (click)="issued.set(null)">{{ 'Dismiss' | t }}</button>
          </div>
          <p class="issued-message">{{ message() }}</p>
          <p class="text-faint issued-once">{{ 'It is shown only now: the server keeps it only as a hash.' | t }}</p>
        </div>
      }

      <div class="card stack">
        <div class="work-bar">
          <div class="field" style="flex: 1 1 16rem; margin-bottom: 0">
            <label for="q">{{ 'Search' | t }}</label>
            <input id="q" type="text" [placeholder]="'name or e-mail' | t" (input)="onQueryInput($event)" />
          </div>
          <div class="field" style="margin-bottom: 0">
            <label for="role">{{ 'Profile or permission' | t }}</label>
            <select id="role" (change)="onRoleChange($event)">
              <option value="">{{ 'Everybody' | t }}</option>
              <optgroup [label]="'Profile' | t">
                @for (meta of profiles; track meta.role) {
                  <option [value]="meta.role">{{ meta.label | t }}</option>
                }
              </optgroup>
              <optgroup [label]="'Permissions' | t">
                @for (meta of permissions; track meta.role) {
                  <option [value]="meta.role">{{ meta.label | t }}</option>
                }
              </optgroup>
            </select>
          </div>
          <div class="field" style="margin-bottom: 0">
            <label for="active">{{ 'Status' | t }}</label>
            <select id="active" (change)="onActiveChange($event)">
              <option value="">{{ 'All' | t }}</option>
              <option value="true">{{ 'Active' | t }}</option>
              <option value="false">{{ 'Deactivated' | t }}</option>
            </select>
          </div>
          @if (passwords()) {
            <button type="button" class="btn btn-primary work-create" (click)="openCreate()">{{ 'Create an account' | t }}</button>
          }
        </div>

        <app-api-error-banner [error]="error()" />

        @if (bulkOutcome(); as outcome) {
          <p class="bulk-outcome" role="status">
            {{ '{done} changed, {skipped} left as they were, {failed} failed.' | t: { done: outcome.done, skipped: outcome.skipped, failed: outcome.failed } }}
            <button type="button" class="btn btn-ghost btn-sm" (click)="bulkOutcome.set(null)">{{ 'Dismiss' | t }}</button>
          </p>
        }

        @if (selected().length > 0) {
          <div class="bulk-bar" role="region" [attr.aria-label]="'Actions on the selected accounts' | t">
            <strong>{{ '{count} selected' | t: { count: selected().length } }}</strong>
            <label class="sr-only" for="bulk-kind">{{ 'Action' | t }}</label>
            <select id="bulk-kind" (change)="bulkKind.set($any($event.target).value)">
              <option value="profile" [selected]="bulkKind() === 'profile'">{{ 'Set the profile' | t }}</option>
              <option value="grant" [selected]="bulkKind() === 'grant'">{{ 'Grant a permission' | t }}</option>
              <option value="revoke" [selected]="bulkKind() === 'revoke'">{{ 'Take a permission away' | t }}</option>
              <option value="deactivate" [selected]="bulkKind() === 'deactivate'">{{ 'Deactivate' | t }}</option>
              <option value="delete" [selected]="bulkKind() === 'delete'">{{ 'Delete' | t }}</option>
            </select>
            @if (bulkKind() === 'profile') {
              <label class="sr-only" for="bulk-profile">{{ 'Profile' | t }}</label>
              <select id="bulk-profile" (change)="bulkProfile.set($any($event.target).value)">
                @for (role of accountRoles; track role) {
                  <option [value]="role" [selected]="role === bulkProfile()">{{ name(role) }}</option>
                }
              </select>
            }
            @if (bulkKind() === 'grant' || bulkKind() === 'revoke') {
              <label class="sr-only" for="bulk-permission">{{ 'Permission' | t }}</label>
              <select id="bulk-permission" (change)="bulkPermission.set($any($event.target).value)">
                @for (meta of permissions; track meta.role) {
                  <option [value]="meta.role" [selected]="meta.role === bulkPermission()">{{ meta.label | t }}</option>
                }
              </select>
            }
            <button type="button" class="btn btn-sm" [class.btn-danger]="bulkKind() === 'delete' || bulkKind() === 'deactivate'" [disabled]="bulkRunning()" (click)="askBulk()">
              {{ bulkRunning() ? ('Working…' | t) : ('Apply' | t) }}
            </button>
            <button type="button" class="btn btn-ghost btn-sm" (click)="selected.set([])">{{ 'Clear the selection' | t }}</button>
          </div>
        }

        <app-data-table
          [loading]="loading()"
          [empty]="!loading() && !error() && rows().length === 0"
          [emptyMessage]="'No users match these filters.' | t"
          [totalItems]="result()?.totalElements ?? null"
          [page]="page()"
          [totalPages]="result()?.totalPages ?? 0"
          (pageChange)="onPageChange($event)"
        >
          <thead>
            <tr>
              <th class="col-check">
                <input
                  type="checkbox"
                  [checked]="allSelected()"
                  [indeterminate]="selected().length > 0 && !allSelected()"
                  [attr.aria-label]="'Select every account on this page' | t"
                  (change)="toggleAll()"
                />
              </th>
              <th>{{ 'Name' | t }}</th>
              <th>{{ 'E-mail' | t }}</th>
              <th>{{ 'Profile' | t }}</th>
              <th>{{ 'Permissions' | t }}</th>
              <th>{{ 'Status' | t }}</th>
              <th class="col-more"><span class="sr-only">{{ 'Open' | t }}</span></th>
            </tr>
          </thead>
          <tbody>
            @for (user of rows(); track user.id) {
              <tr
                class="user-row"
                tabindex="0"
                [class.is-selected]="isSelected(user)"
                [attr.aria-selected]="isSelected(user)"
                [attr.aria-label]="'{name}, {email}. Enter opens it, Space selects it.' | t: { name: fullName(user), email: user.email }"
                (click)="onRowClick($event, user)"
                (keydown.enter)="openPanel(user, $any($event.currentTarget))"
                (keydown.space)="$event.preventDefault(); toggleSelect(user)"
              >
                <td class="col-check">
                  <input
                    type="checkbox"
                    tabindex="-1"
                    [checked]="isSelected(user)"
                    [disabled]="isSelf(user)"
                    [title]="isSelf(user) ? ('Your own account is never changed in bulk.' | t) : ''"
                    [attr.aria-label]="'Select {name}' | t: { name: fullName(user) }"
                    (change)="toggleSelect(user)"
                  />
                </td>
                <td>
                  {{ fullName(user) }}
                  @if (isSelf(user)) {
                    <span class="text-muted you">({{ 'you' | t }})</span>
                  }
                </td>
                <td>
                  <button
                    type="button"
                    class="email"
                    [class.expanded]="expanded().includes(user.id)"
                    [title]="user.email"
                    [attr.aria-label]="user.email"
                    [attr.aria-expanded]="expanded().includes(user.id)"
                    (click)="toggleEmail(user)"
                  >
                    {{ expanded().includes(user.id) ? user.email : short(user.email) }}
                  </button>
                </td>
                <td>
                  @let profile = profileOf(user);
                  <span class="badge role-chip" [class]="'badge-' + profile.tone">
                    <ng-container [ngTemplateOutlet]="iconTpl" [ngTemplateOutletContext]="{ $implicit: profile.icon }" />
                    {{ profile.label | t }}
                  </span>
                </td>
                <td>
                  <span class="chips">
                    @for (meta of permissionsOf(user); track meta.role) {
                      <span class="badge role-chip" [class]="'badge-' + meta.tone">
                        <ng-container [ngTemplateOutlet]="iconTpl" [ngTemplateOutletContext]="{ $implicit: meta.icon }" />
                        {{ meta.label | t }}
                      </span>
                    } @empty {
                      <span class="text-faint" [attr.aria-label]="'No permissions' | t">—</span>
                    }
                  </span>
                </td>
                <td>
                  <span class="badge" [class]="user.active ? 'badge-success' : 'badge-neutral'">
                    {{ user.active ? ('active' | t) : ('deactivated' | t) }}
                  </span>
                </td>
                <td class="col-more">
                  <button
                    type="button"
                    class="btn btn-ghost btn-sm more"
                    tabindex="-1"
                    [attr.aria-label]="'Open {name}' | t: { name: fullName(user) }"
                    [title]="'Open' | t"
                    (click)="$event.stopPropagation(); openPanel(user, $any($event.currentTarget).closest('tr'))"
                  >
                    <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 12h.01M12 12h.01M19 12h.01" stroke-width="3" /></svg>
                  </button>
                </td>
              </tr>
            }
          </tbody>
        </app-data-table>
      </div>
    </div>

    <dialog #panel class="panel" [attr.aria-label]="'Account' | t" (close)="onPanelClosed()">
      @if (open(); as user) {
        <div class="panel-head">
          <div>
            <h2>{{ fullName(user) }}</h2>
            <p class="mono panel-email">{{ user.email }}</p>
            <app-copy-button [text]="user.email" [ghost]="true" [label]="'Copy the e-mail' | t" />
          </div>
          <button type="button" class="btn btn-ghost btn-sm" (click)="closePanel()" [attr.aria-label]="'Close' | t">✕</button>
        </div>
        <div class="panel-body stack">
          <app-api-error-banner [error]="rolesError()" />
          <form (submit)="$event.preventDefault(); saveRoles()" class="stack roles-form">
            <div class="field">
              <label for="roles-profile">{{ 'Profile' | t }}</label>
              <select id="roles-profile" (change)="profileRole.set($any($event.target).value)">
                @if (profileRole() === null) {
                  <option value="" disabled selected>{{ 'No role: choose one' | t }}</option>
                }
                @for (role of accountRoles; track role) {
                  <option [value]="role" [selected]="role === profileRole()">{{ name(role) }}</option>
                }
              </select>
              @if (profileRole() === null) {
                <span class="hint">{{ 'The Microsoft directory does not classify this account, so the app shows it only the map and its profile. Choose what it is.' | t }}</span>
              } @else {
                <span class="hint">{{ 'What the KApp app shows. It overrides what the Microsoft directory says about this account.' | t }}</span>
              }
            </div>
            <fieldset class="field permissions">
              <legend>{{ 'Permissions' | t }}</legend>
              @for (choice of permissionChoices; track choice.role) {
                <label class="permission">
                  <input type="checkbox" [checked]="chosen().includes(choice.role)" [disabled]="locked(user, choice.role)" (change)="toggle(choice.role)" />
                  <span><strong>{{ choice.name | t }}</strong> · {{ choice.opens | t }}</span>
                </label>
              }
              @if (isSelf(user)) {
                <span class="hint">{{ 'You cannot take administration away from yourself: the portal always keeps somebody who can manage it.' | t }}</span>
              }
            </fieldset>
            <p class="hint" style="margin:0">{{ 'The change reaches their sessions when they next renew, within the hour.' | t }}</p>
            <div class="row">
              <button type="submit" class="btn btn-primary" [disabled]="savingRoles() || profileRole() === null">
                {{ savingRoles() ? ('Saving…' | t) : ('Save the profile and permissions' | t) }}
              </button>
            </div>
          </form>

          <section class="stack panel-section" [attr.aria-label]="'The account' | t">
            <h3>{{ 'The account' | t }}</h3>
            @if (isSelf(user)) {
              <p class="hint">{{ 'This is your own account. Deactivating it would sign you out and there is no way back in from here.' | t }}</p>
            } @else {
              <div class="row">
                <button type="button" class="btn btn-sm" [class.btn-danger]="user.active" [disabled]="updatingId() === user.id" (click)="askToggleActive(user)">
                  {{ user.active ? ('Deactivate' | t) : ('Activate' | t) }}
                </button>
                @if (passwords()) {
                  <button type="button" class="btn btn-sm" [disabled]="updatingId() === user.id" (click)="askTemporaryPassword(user)">
                    {{ 'Temporary password' | t }}
                  </button>
                }
                @if (!user.roles.includes('ROLE_ADMIN')) {
                  <button type="button" class="btn btn-sm btn-danger" [disabled]="updatingId() === user.id" (click)="askDelete(user)">
                    {{ 'Delete' | t }}
                  </button>
                }
              </div>
              @if (user.roles.includes('ROLE_ADMIN')) {
                <p class="hint">{{ "An administrator's account is not deleted from here: take administration away first." | t }}</p>
              }
            }
          </section>

          <details>
            <summary>{{ 'The record, as the directory sends it' | t }}</summary>
            <app-json-view [value]="user" />
          </details>
        </div>
      }
    </dialog>

    <app-modal #confirmModal [title]="confirming()?.title ?? ''">
      @if (confirming(); as ask) {
        <div class="stack">
          <p style="margin:0">{{ ask.body }}</p>
          <div class="row">
            <button type="button" class="btn" [class.btn-danger]="ask.danger" [class.btn-primary]="!ask.danger" (click)="confirmYes()">{{ ask.action }}</button>
            <button type="button" class="btn" (click)="confirmModal.close()">{{ 'Cancel' | t }}</button>
          </div>
        </div>
      }
    </app-modal>

    @if (passwords()) {
    <app-modal #createModal [title]="'Create an account' | t" (closed)="createError.set(null)">
      <app-api-error-banner [error]="createError()" />
      <form [formGroup]="createForm" (ngSubmit)="createAccount()" class="stack">
        <p class="hint" style="margin:0">
          {{ 'You get a temporary password to hand over. The first time the person signs in, they choose their own.' | t }}
        </p>
        <div class="row spread">
          <div class="field" style="flex: 1 1 10rem" [class.invalid]="invalid('firstName')">
            <label for="acc-first">{{ 'First names' | t }}</label>
            <input id="acc-first" type="text" formControlName="firstName" autocomplete="off" />
          </div>
          <div class="field" style="flex: 1 1 10rem" [class.invalid]="invalid('lastName')">
            <label for="acc-last">{{ 'Last names' | t }}</label>
            <input id="acc-last" type="text" formControlName="lastName" autocomplete="off" />
          </div>
        </div>
        <div class="field" [class.invalid]="invalid('email')">
          <label for="acc-email">{{ 'E-mail' | t }}</label>
          <input id="acc-email" type="email" formControlName="email" autocomplete="off" />
          @if (invalid('email')) {
            <span class="error">{{ 'Write an e-mail address, such as name@konradlorenz.edu.co.' | t }}</span>
          }
        </div>
        <div class="field">
          <label for="acc-role">{{ 'Profile' | t }}</label>
          <select id="acc-role" formControlName="profileRole">
            @for (role of accountRoles; track role) {
              <option [value]="role">{{ name(role) }}</option>
            }
          </select>
        </div>
        <div class="row">
          <button type="submit" class="btn btn-primary" [disabled]="creating()">
            {{ creating() ? ('Creating…' | t) : ('Create the account' | t) }}
          </button>
          <button type="button" class="btn" (click)="createModal.close()">{{ 'Cancel' | t }}</button>
        </div>
      </form>
    </app-modal>
    }
  `,
  styles: `
    .col-check {
      width: 2.25rem;
    }
    .col-more {
      width: 2.75rem;
      text-align: right;
    }
    .user-row {
      cursor: pointer;
    }
    .user-row:hover {
      background: var(--bg-inset);
    }
    .user-row.is-selected {
      background: color-mix(in srgb, var(--focus-ring) 14%, transparent);
    }
    .user-row:focus-visible {
      outline: 2px solid var(--focus-ring);
      outline-offset: -2px;
    }
    .you {
      font-size: 0.75rem;
    }
    .email {
      font: inherit;
      font-family: var(--font-mono, ui-monospace, monospace);
      font-size: 0.8125rem;
      background: none;
      border: 0;
      padding: 0.1rem 0.2rem;
      color: inherit;
      cursor: pointer;
      max-width: 14rem;
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
      border-radius: 0.25rem;
    }
    .email.expanded {
      max-width: none;
    }
    .chips {
      display: inline-flex;
      flex-wrap: wrap;
      gap: 0.25rem;
    }
    .role-chip {
      gap: 0.3rem;
    }
    .chip-icon,
    .more svg {
      fill: none;
      stroke: currentColor;
      stroke-width: 2;
      stroke-linecap: round;
      stroke-linejoin: round;
    }
    .bulk-bar {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: 0.5rem;
      padding: 0.5rem 0.75rem;
      border-radius: 0.5rem;
      background: var(--primary-bg);
    }
    .bulk-bar select {
      width: auto;
    }
    .bulk-outcome {
      margin: 0;
      display: flex;
      align-items: center;
      gap: 0.5rem;
    }
    .panel {
      margin: 0 0 0 auto;
      height: 100vh;
      max-height: 100vh;
      width: min(30rem, 100vw);
      padding: 0;
      border: 0;
      border-left: 1px solid var(--border);
      background: var(--bg-elevated, var(--bg));
      color: inherit;
    }
    .panel::backdrop {
      background: rgb(0 0 0 / 0.35);
    }
    .panel-head {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 0.5rem;
      padding: 1rem 1.25rem;
      border-bottom: 1px solid var(--border);
    }
    .panel-head h2 {
      margin: 0;
      font-size: 1.05rem;
    }
    .panel-email {
      margin: 0.25rem 0 0.35rem;
      font-size: 0.8125rem;
      overflow-wrap: anywhere;
    }
    .panel-body {
      padding: 1.25rem;
    }
    .panel-section h3 {
      margin: 0;
      font-size: 0.9rem;
    }
    .permissions {
      border: 0;
      padding: 0;
      margin: 0;
      display: flex;
      flex-direction: column;
      gap: 0.4rem;
    }
    .permission {
      display: flex;
      gap: 0.5rem;
      align-items: baseline;
      font-weight: normal;
    }
    .issued {
      border-color: var(--primary-brand);
    }
    .issued-head {
      margin: 0;
      font-weight: 600;
    }
    .issued-email {
      margin: 0.1rem 0 0;
    }
    .issued-code {
      margin: 0.35rem 0;
      font-size: 1.5rem;
      font-weight: 700;
      letter-spacing: 0.08em;
      user-select: all;
    }
    .issued-when {
      margin: 0 0 0.75rem;
    }
    .issued-once {
      margin: 0.5rem 0 0;
      font-size: 0.8125rem;
    }
    .issued-message {
      margin: 0.75rem 0 0;
      padding: 0.6rem 0.75rem;
      border-radius: 0.5rem;
      background: var(--bg-inset);
      font-size: 0.875rem;
      user-select: all;
    }
  `,
})
export class UsersPage {
  private readonly usersService = inject(UsersService);
  private readonly tokens = inject(TokenStore);
  private readonly accounts = inject(AccountsService);
  private readonly microsoft = inject(MicrosoftSignInService);

  readonly profiles = PROFILE_META;
  readonly permissions = PERMISSION_META;
  readonly permissionChoices = PERMISSION_CHOICES;
  readonly accountRoles = ACCOUNT_ROLES;

  readonly page = signal(0);
  readonly role = signal<DirectoryRole | ''>('');
  readonly active = signal<'' | 'true' | 'false'>('');
  readonly q = signal('');

  readonly loading = signal(false);
  readonly error = signal<ApiError | null>(null);
  readonly result = signal<PageResponse<DirectoryEntry> | null>(null);
  readonly rows = computed(() => this.result()?.content ?? []);

  readonly updatingId = signal<string | null>(null);
  /** Rows whose address is shown whole. */
  readonly expanded = signal<string[]>([]);

  @ViewChild('panel') private panelRef?: ElementRef<HTMLDialogElement>;
  @ViewChild('confirmModal') private confirmModal?: ModalComponent;
  @ViewChild('createModal') private createModal?: ModalComponent;

  /** The account open in the side panel, and the row focus returns to when it closes. */
  readonly open = signal<DirectoryEntry | null>(null);
  private returnFocus: HTMLElement | null = null;

  /** The open account's profile role and permissions, as chosen so far. Null: no role yet. */
  readonly profileRole = signal<AccountRole | null>('ROLE_STAFF');
  readonly chosen = signal<string[]>([]);
  readonly savingRoles = signal(false);
  readonly rolesError = signal<ApiError | null>(null);

  readonly confirming = signal<Confirmation | null>(null);

  /** Ids selected on this page. Never the signed-in administrator's. */
  readonly selected = signal<string[]>([]);
  readonly bulkKind = signal<BulkKind>('grant');
  readonly bulkProfile = signal<AccountRole>('ROLE_STUDENT');
  readonly bulkPermission = signal<string>('ROLE_RECEPTION');
  readonly bulkRunning = signal(false);
  readonly bulkOutcome = signal<BulkOutcome | null>(null);
  readonly allSelected = computed(() => {
    const selectable = this.rows().filter((user) => !this.isSelf(user));
    return selectable.length > 0 && selectable.every((user) => this.selected().includes(user.id));
  });

  /**
   * Whether the server takes passwords at all. Temporary passwords and accounts created with one
   * belong to local sign-in, which answers 404 anywhere it is off, so their buttons show only when
   * the server says it is on. Until it answers, and when it cannot be asked, they stay hidden:
   * a button that can only fail is worse than none.
   */
  readonly passwords = signal(false);

  /** What the page says it does: creating an account belongs to passwords too. */
  readonly can = computed(() => [
    t('Open an account to change its profile, its permissions or its status'),
    t('Select several accounts and change them at once'),
    t('Search by name or e-mail'),
    t('Filter by profile, by permission and by status'),
    ...(this.passwords() ? [t('Create an account, with a temporary password to hand over')] : []),
  ]);
  readonly note = computed(() =>
    this.passwords()
      ? t('A temporary password works for 7 days and signs nobody in by itself: the first time, the person chooses their own. Deactivating takes access away, and can be undone.')
      : t('Deactivating takes access away, and can be undone.'));

  readonly creating = signal(false);
  readonly createError = signal<ApiError | null>(null);
  /** The temporary password just issued, shown once: the server keeps only its hash. */
  readonly issued = signal<{ password: TemporaryPassword; name: string; created: boolean } | null>(null);
  createForm = this.blankAccount();
  /** Bumped to list the users again. */
  private readonly refresh = signal(0);

  /** What to send the person, ready to paste into an e-mail or a chat. */
  readonly message = computed(() => {
    const given = this.issued();
    if (!given) return '';
    return t('Hi {name}: your KApp account is ready. Sign in with {email} and the temporary password {password}; the first time, it asks you to choose your own. It works until {date}.', {
      name: given.name,
      email: given.password.email,
      password: given.password.temporaryPassword,
      date: formatDate(given.password.expiresAt, 'dd MMM y, HH:mm', locale()),
    });
  });

  private debounceHandle?: ReturnType<typeof setTimeout>;

  constructor() {
    this.microsoft.options().then(
      (options) => this.passwords.set(options.localSignIn === true),
      () => this.passwords.set(false),
    );
  }

  private readonly fetchEffect = effect(() => {
    this.refresh();
    const filters = {
      page: this.page(),
      size: PAGE_SIZE,
      role: this.role() || undefined,
      active: this.active() === '' ? undefined : this.active() === 'true',
      q: this.q() || undefined,
    };
    this.loading.set(true);
    this.error.set(null);

    this.usersService.list(filters).subscribe({
      next: (page) => {
        this.result.set(page);
        this.selected.set([]);
        this.loading.set(false);
      },
      error: (err: unknown) => {
        this.loading.set(false);
        this.error.set(err instanceof AppHttpError ? err.apiError : null);
      },
    });
  });

  // ---- what a row shows ----------------------------------------------------------------

  fullName(user: DirectoryEntry): string {
    return `${user.firstName} ${user.lastName}`;
  }

  profileOf(user: DirectoryEntry): RoleMeta {
    return profileOf(user.roles);
  }

  permissionsOf(user: DirectoryEntry): RoleMeta[] {
    return permissionsOf(user.roles);
  }

  name(role: string): string {
    return roleName(role);
  }

  short(email: string): string {
    return shortEmail(email);
  }

  toggleEmail(user: DirectoryEntry): void {
    this.expanded.update((ids) => (ids.includes(user.id) ? ids.filter((id) => id !== user.id) : [...ids, user.id]));
  }

  // ---- filters -------------------------------------------------------------------------

  onQueryInput(event: Event): void {
    const value = (event.target as HTMLInputElement).value;
    clearTimeout(this.debounceHandle);
    this.debounceHandle = setTimeout(() => {
      this.page.set(0);
      this.q.set(value);
    }, 300);
  }

  onRoleChange(event: Event): void {
    this.page.set(0);
    this.role.set((event.target as HTMLSelectElement).value as DirectoryRole | '');
  }

  onActiveChange(event: Event): void {
    this.page.set(0);
    this.active.set((event.target as HTMLSelectElement).value as '' | 'true' | 'false');
  }

  onPageChange(page: number): void {
    this.page.set(page);
  }

  // ---- the side panel ------------------------------------------------------------------

  /** A click on the row opens it; one on its checkbox, its address or its button does what that one does. */
  onRowClick(event: MouseEvent, user: DirectoryEntry): void {
    const target = event.target as HTMLElement;
    if (target.closest('input, button, a, label')) {
      return;
    }
    this.openPanel(user, event.currentTarget as HTMLElement);
  }

  openPanel(user: DirectoryEntry, from: HTMLElement | null = null): void {
    this.returnFocus = from;
    this.open.set(user);
    this.profileRole.set((user.roles.find((role) => (ACCOUNT_ROLES as readonly string[]).includes(role)) as AccountRole | undefined) ?? null);
    this.chosen.set(permissionRoles(user.roles));
    this.rolesError.set(null);
    this.panelRef?.nativeElement.showModal?.();
  }

  closePanel(): void {
    this.panelRef?.nativeElement.close?.();
  }

  /** Focus goes back to the row it came from, so a keyboard user is where they were. */
  onPanelClosed(): void {
    this.open.set(null);
    this.returnFocus?.focus();
    this.returnFocus = null;
  }

  toggle(role: string): void {
    this.chosen.update((roles) => (roles.includes(role) ? roles.filter((r) => r !== role) : [...roles, role]));
  }

  /** Your own administration, which the server will not let you drop: the box says so first. */
  locked(user: DirectoryEntry, role: string): boolean {
    return role === 'ROLE_ADMIN' && this.isSelf(user);
  }

  /** Exactly the profile role and permissions chosen; the row shows the roles the server answers with. */
  saveRoles(): void {
    const user = this.open();
    const profileRole = this.profileRole();
    if (!user || !profileRole || this.savingRoles()) {
      return;
    }
    this.savingRoles.set(true);
    this.rolesError.set(null);
    const permissions = PORTAL_PERMISSIONS.filter((role) => this.chosen().includes(role));
    this.accounts.setRoles(user.id, { profileRole, permissions }).subscribe({
      next: (answer) => {
        this.savingRoles.set(false);
        this.replace({ ...user, roles: answer.roles as DirectoryRole[] });
      },
      error: (err: unknown) => {
        this.savingRoles.set(false);
        this.rolesError.set(err instanceof AppHttpError ? err.apiError : null);
      },
    });
  }

  /** A row brought up to date, in the table and in the panel if it is open. */
  private replace(updated: DirectoryEntry): void {
    this.result.update((current) =>
      current ? { ...current, content: current.content.map((u) => (u.id === updated.id ? updated : u)) } : current,
    );
    if (this.open()?.id === updated.id) {
      this.open.set(updated);
    }
  }

  // ---- confirmations -------------------------------------------------------------------

  private ask(confirmation: Confirmation): void {
    this.confirming.set(confirmation);
    this.confirmModal?.open();
  }

  confirmYes(): void {
    const ask = this.confirming();
    this.confirmModal?.close();
    this.confirming.set(null);
    ask?.run();
  }

  askToggleActive(user: DirectoryEntry): void {
    const activating = !user.active;
    this.ask({
      title: activating ? t('Reactivate {email}?', { email: user.email }) : t('Deactivate {email}?', { email: user.email }),
      body: activating ? t('They can sign in again.') : t('They are signed out within the hour and cannot sign in again until somebody reactivates them.'),
      action: activating ? t('Activate') : t('Deactivate'),
      danger: !activating,
      run: () => this.setActive(user, activating),
    });
  }

  askTemporaryPassword(user: DirectoryEntry): void {
    this.ask({
      title: t('A new temporary password for {name}?', { name: this.fullName(user) }),
      body: t('Give {email} a new temporary password? The one they have stops working at once.', { email: user.email }),
      action: t('Temporary password'),
      danger: false,
      run: () => this.newTemporaryPassword(user),
    });
  }

  askDelete(user: DirectoryEntry): void {
    this.ask({
      title: t('Delete {name}?', { name: this.fullName(user) }),
      body: t('Delete the account of {email} for good? Their profile goes with it, and it cannot be undone. Deactivating keeps it.', { email: user.email }),
      action: t('Delete'),
      danger: true,
      run: () => this.deleteAccount(user),
    });
  }

  private setActive(user: DirectoryEntry, active: boolean): void {
    this.updatingId.set(user.id);
    this.usersService.setStatus(user.id, active).subscribe({
      next: (updated) => {
        this.updatingId.set(null);
        this.replace(updated);
      },
      error: (err: unknown) => {
        this.updatingId.set(null);
        this.error.set(err instanceof AppHttpError ? err.apiError : null);
      },
    });
  }

  /** The account and its profile, for good: the person can no longer sign in, and leaves the list. */
  deleteAccount(user: DirectoryEntry): void {
    this.updatingId.set(user.id);
    this.accounts.delete(user.id).subscribe({
      next: () => {
        this.updatingId.set(null);
        this.closePanel();
        this.refresh.update((n) => n + 1);
      },
      error: (err: unknown) => {
        this.updatingId.set(null);
        this.error.set(err instanceof AppHttpError ? err.apiError : null);
      },
    });
  }

  /** For somebody who forgot their password: the one they had stops working at once. */
  newTemporaryPassword(user: DirectoryEntry): void {
    this.updatingId.set(user.id);
    this.accounts.issueTemporaryPassword(user.id).subscribe({
      next: (password) => {
        this.updatingId.set(null);
        this.closePanel();
        this.issued.set({ password, name: this.fullName(user), created: false });
      },
      error: (err: unknown) => {
        this.updatingId.set(null);
        this.error.set(err instanceof AppHttpError ? err.apiError : null);
      },
    });
  }

  // ---- bulk ----------------------------------------------------------------------------

  isSelected(user: DirectoryEntry): boolean {
    return this.selected().includes(user.id);
  }

  toggleSelect(user: DirectoryEntry): void {
    if (this.isSelf(user)) {
      return;
    }
    this.selected.update((ids) => (ids.includes(user.id) ? ids.filter((id) => id !== user.id) : [...ids, user.id]));
  }

  toggleAll(): void {
    this.selected.set(this.allSelected() ? [] : this.rows().filter((user) => !this.isSelf(user)).map((user) => user.id));
  }

  askBulk(): void {
    const count = this.selected().length;
    const kind = this.bulkKind();
    const what =
      kind === 'profile'
        ? t('Set the profile of {count} accounts to {role}?', { count, role: roleName(this.bulkProfile()) })
        : kind === 'grant'
          ? t('Grant {permission} to {count} accounts?', { count, permission: roleName(this.bulkPermission()) })
          : kind === 'revoke'
            ? t('Take {permission} away from {count} accounts?', { count, permission: roleName(this.bulkPermission()) })
            : kind === 'deactivate'
              ? t('Deactivate {count} accounts?', { count })
              : t('Delete {count} accounts for good?', { count });
    this.ask({
      title: what,
      body:
        kind === 'delete'
          ? t('Their profiles go with them, and it cannot be undone. Administrators are left as they are.')
          : kind === 'grant' || kind === 'revoke'
            ? t('An account with no profile yet is left as it is: give it one first.')
            : t('Your own account is never changed in bulk.'),
      action: kind === 'delete' ? t('Delete {count} accounts', { count }) : t('Apply'),
      danger: kind === 'delete' || kind === 'deactivate',
      run: () => this.runBulk(kind),
    });
  }

  /**
   * One request per account, one after the other: the API has no bulk endpoint, and a failure on
   * one account must not stop the rest. An account the action does not apply to is left as it is
   * and counted apart.
   */
  runBulk(kind: BulkKind): void {
    const users = this.rows().filter((user) => this.selected().includes(user.id) && !this.isSelf(user));
    this.bulkRunning.set(true);
    this.bulkOutcome.set(null);
    from(users)
      .pipe(
        concatMap((user) => {
          const step = this.bulkStep(kind, user);
          return step === null
            ? of('skipped' as const)
            : step.pipe(
                map(() => 'done' as const),
                catchError(() => of('failed' as const)),
              );
        }),
        toArray(),
      )
      .subscribe((outcomes) => {
        this.bulkRunning.set(false);
        this.bulkOutcome.set({
          done: outcomes.filter((o) => o === 'done').length,
          skipped: outcomes.filter((o) => o === 'skipped').length,
          failed: outcomes.filter((o) => o === 'failed').length,
        });
        this.selected.set([]);
        this.refresh.update((n) => n + 1);
      });
  }

  /** The request a bulk action makes for one account, or null when it does not apply to it. */
  bulkStep(kind: BulkKind, user: DirectoryEntry): Observable<unknown> | null {
    const profile = user.roles.find((role) => (ACCOUNT_ROLES as readonly string[]).includes(role)) as AccountRole | undefined;
    const permissions = permissionRoles(user.roles);
    switch (kind) {
      case 'profile':
        return profile === this.bulkProfile() ? null : this.accounts.setRoles(user.id, { profileRole: this.bulkProfile(), permissions });
      case 'grant': {
        const permission = this.bulkPermission();
        if (!profile || permissions.includes(permission)) return null;
        return this.accounts.setRoles(user.id, { profileRole: profile, permissions: PORTAL_PERMISSIONS.filter((p) => p === permission || permissions.includes(p)) });
      }
      case 'revoke': {
        const permission = this.bulkPermission();
        if (!profile || !permissions.includes(permission)) return null;
        return this.accounts.setRoles(user.id, { profileRole: profile, permissions: permissions.filter((p) => p !== permission) });
      }
      case 'deactivate':
        return user.active ? this.usersService.setStatus(user.id, false) : null;
      case 'delete':
        return user.roles.includes('ROLE_ADMIN') ? null : this.accounts.delete(user.id);
    }
  }

  // ---- creating an account -------------------------------------------------------------

  private blankAccount() {
    return new FormGroup({
      firstName: new FormControl('', { nonNullable: true, validators: [Validators.required, Validators.maxLength(50)] }),
      lastName: new FormControl('', { nonNullable: true, validators: [Validators.required, Validators.maxLength(50)] }),
      email: new FormControl('', { nonNullable: true, validators: [Validators.required, Validators.email, Validators.maxLength(100)] }),
      profileRole: new FormControl<AccountRole>('ROLE_PROFESSOR', { nonNullable: true }),
    });
  }

  invalid(name: 'firstName' | 'lastName' | 'email'): boolean {
    const control = this.createForm.controls[name];
    return control.invalid && control.touched;
  }

  openCreate(): void {
    this.createForm = this.blankAccount();
    this.createError.set(null);
    this.createModal?.open();
  }

  /** The account and its profile, at once, with a temporary password to hand over. */
  createAccount(): void {
    const raw = this.createForm.getRawValue();
    if (this.createForm.invalid) {
      this.createForm.markAllAsTouched();
      return;
    }
    this.creating.set(true);
    this.createError.set(null);
    const name = `${raw.firstName.trim()} ${raw.lastName.trim()}`;
    this.accounts
      .create({
        email: raw.email.trim(),
        firstName: raw.firstName.trim(),
        lastName: raw.lastName.trim(),
        profileRole: raw.profileRole,
      })
      .subscribe({
        next: (password) => {
          this.creating.set(false);
          this.createModal?.close();
          this.issued.set({ password, name, created: true });
          this.refresh.update((n) => n + 1);
        },
        error: (err: unknown) => {
          this.creating.set(false);
          this.createError.set(err instanceof AppHttpError ? err.apiError : null);
        },
      });
  }

  /**
   * Your own row, which you may not switch off, delete or change in bulk.
   *
   * <p>Deactivating an account genuinely removes access now. Turning your own off signs you out of
   * a portal you cannot let yourself back into; the way back is editing MongoDB by hand.
   *
   * <p>This is not the whole problem: any administrator can still switch off another. That needs a
   * decision about what an administrator may do to another administrator, recorded as S14 in
   * SECURITY-AUDIT.md rather than guessed at here.
   */
  isSelf(user: DirectoryEntry): boolean {
    return user.id === this.tokens.decoded()?.claims.sub;
  }
}
