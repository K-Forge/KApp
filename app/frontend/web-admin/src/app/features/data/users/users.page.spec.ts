import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideRouter } from '@angular/router';
import { of } from 'rxjs';
import { vi } from 'vitest';
import { MicrosoftSignInService, type SignInOptions } from '../../../core/auth/microsoft-sign-in.service';
import { TokenStore } from '../../../core/auth/token.store';
import { AccountsService, type AccountRequest } from './accounts.service';
import { UsersPage } from './users.page';
import type { DirectoryEntry } from './user.model';

function profile(id: string): DirectoryEntry {
  return {
    id,
    email: `${id}@kforge.dev`,
    firstName: 'A',
    lastName: 'B',
    avatarUrl: null,
    roles: ['ROLE_STAFF', 'ROLE_ADMIN'],
    active: true,
  };
}

describe('UsersPage', () => {
  let page: UsersPage;
  const issued = (email: string, role: string) => ({
    userId: 'u-1',
    email,
    roles: [role],
    temporaryPassword: 'K7QM-X2RP-94TB',
    expiresAt: '2026-10-08T15:00:00Z',
  });
  const create = vi.fn((request: AccountRequest) => of(issued(request.email, request.profileRole)));
  const issueTemporaryPassword = vi.fn(() => of(issued('pepita@kforge.dev', 'ROLE_STUDENT')));
  const deleteAccount = vi.fn(() => of(undefined));
  const setRoles = vi.fn((userId: string, request: { profileRole: string; permissions: string[] }) =>
    of({ userId, roles: [request.profileRole, ...request.permissions] }));

  // What GET /auth/sign-in-options answers; a rejection is a server that could not be asked.
  const options = vi.fn((): Promise<SignInOptions> => Promise.resolve({ microsoft: null, localSignIn: true }));

  beforeEach(async () => {
    options.mockClear();
    await TestBed.configureTestingModule({
      imports: [UsersPage],
      providers: [
        provideHttpClient(),
        provideRouter([]),
        {
          provide: TokenStore,
          useValue: { decoded: () => ({ claims: { sub: 'me' } }) },
        },
        { provide: MicrosoftSignInService, useValue: { options } },
        { provide: AccountsService, useValue: { create, issueTemporaryPassword, delete: deleteAccount, setRoles } },
      ],
    }).compileComponents();
    page = TestBed.createComponent(UsersPage).componentInstance;
  });

  // Deactivating now genuinely removes access, so switching your own account off means editing
  // MongoDB by hand to get back in.
  it('will not let you switch off your own account', () => {
    expect(page.isSelf(profile('me'))).toBe(true);
  });

  it('still lets you switch off somebody else', () => {
    expect(page.isSelf(profile('someone-else'))).toBe(false);
  });

  it('creates a professor account and shows its temporary password, with the message to send', () => {
    page.createForm.setValue({ firstName: ' Ana ', lastName: 'Ruiz', email: 'ana.ruiz@konradlorenz.edu.co', profileRole: 'ROLE_PROFESSOR' });

    page.createAccount();

    expect(create.mock.calls.at(-1)![0]).toEqual({ email: 'ana.ruiz@konradlorenz.edu.co', firstName: 'Ana', lastName: 'Ruiz', profileRole: 'ROLE_PROFESSOR' });
    expect(page.issued()).toMatchObject({ name: 'Ana Ruiz', created: true, password: { temporaryPassword: 'K7QM-X2RP-94TB' } });
    expect(page.message()).toContain('K7QM-X2RP-94TB');
    expect(page.message()).toContain('ana.ruiz@konradlorenz.edu.co');
  });

  it('creates a student or an administrative employee with no code at all: KApp keeps none', () => {
    for (const profileRole of ['ROLE_STUDENT', 'ROLE_STAFF'] as const) {
      page.createForm.setValue({ firstName: 'Pepito', lastName: 'Perez', email: 'pepito@konradlorenz.edu.co', profileRole });
      page.createAccount();
      expect(create.mock.calls.at(-1)![0]).toEqual({ email: 'pepito@konradlorenz.edu.co', firstName: 'Pepito', lastName: 'Perez', profileRole });
    }
  });

  it('gives somebody else a new temporary password once it is confirmed', () => {
    issueTemporaryPassword.mockClear();
    page.askTemporaryPassword(profile('someone-else'));
    expect(issueTemporaryPassword).not.toHaveBeenCalled();
    page.confirmYes();
    expect(issueTemporaryPassword).toHaveBeenCalledWith('someone-else');
    expect(page.issued()).toMatchObject({ created: false });
  });

  // #245: a dialog that names the account, instead of the browser's confirm.
  it('deletes the account of somebody else once a dialog naming it is confirmed', () => {
    deleteAccount.mockClear();
    page.askDelete({ ...profile('someone-else'), firstName: 'Pepito', lastName: 'Perez' });
    expect(page.confirming()?.title).toContain('Pepito Perez');
    expect(page.confirming()?.body).toContain('someone-else@kforge.dev');
    expect(deleteAccount).not.toHaveBeenCalled();

    page.confirmYes();
    expect(deleteAccount).toHaveBeenCalledWith('someone-else');
    expect(page.confirming()).toBeNull();
  });

  it('opens the permissions of an account as it holds them, and sends exactly what is chosen', () => {
    const someone = { ...profile('someone-else'), roles: ['ROLE_PROFESSOR', 'ROLE_RECEPTION'] } as DirectoryEntry;
    page.result.set({ content: [someone], page: 0, size: 20, totalElements: 1, totalPages: 1, first: true, last: true });

    page.openPanel(someone);
    expect(page.open()).toBe(someone);
    expect(page.profileRole()).toBe('ROLE_PROFESSOR');
    expect(page.chosen()).toEqual(['ROLE_RECEPTION']);

    page.toggle('ROLE_RECEPTION');
    page.toggle('ROLE_WELLBEING');
    page.toggle('ROLE_ADMIN');
    page.saveRoles();

    // In the contract's order, whatever order they were ticked in.
    expect(setRoles).toHaveBeenCalledWith('someone-else', { profileRole: 'ROLE_PROFESSOR', permissions: ['ROLE_ADMIN', 'ROLE_WELLBEING'] });
    expect(page.result()?.content[0].roles).toEqual(['ROLE_PROFESSOR', 'ROLE_ADMIN', 'ROLE_WELLBEING']);
  });

  // Testers saw an account the directory does not classify as "Administrativo": it has no role now,
  // and the dialog asks for one instead of quietly saving staff.
  it('asks for a role for an account with none, and saves the one chosen', () => {
    const nobody = { ...profile('sin-rol'), roles: ['ROLE_UNASSIGNED'] } as DirectoryEntry;
    page.result.set({ content: [nobody], page: 0, size: 20, totalElements: 1, totalPages: 1, first: true, last: true });
    setRoles.mockClear();

    page.openPanel(nobody);
    expect(page.profileRole()).toBeNull();
    page.saveRoles();
    expect(setRoles).not.toHaveBeenCalled();

    page.profileRole.set('ROLE_STUDENT');
    page.saveRoles();
    expect(setRoles).toHaveBeenCalledWith('sin-rol', { profileRole: 'ROLE_STUDENT', permissions: [] });
    expect(page.result()?.content[0].roles).toEqual(['ROLE_STUDENT']);
  });

  // The server refuses it (400); the box is locked so nobody has to find out that way.
  it('locks your own administration, and only that', () => {
    expect(page.locked(profile('me'), 'ROLE_ADMIN')).toBe(true);
    expect(page.locked(profile('me'), 'ROLE_RECEPTION')).toBe(false);
    expect(page.locked(profile('someone-else'), 'ROLE_ADMIN')).toBe(false);
  });

  // Saving went through the form's own submit, which the page has to catch: a plain form with no
  // formGroup gets no ngSubmit, and the browser reloaded the page instead of sending anything.
  it('saves when the dialog form is submitted, without leaving the page', () => {
    // jsdom has no <dialog> methods; the dialog closes after a save.
    const proto = HTMLDialogElement.prototype as { close?: () => void };
    const had = proto.close;
    proto.close ??= () => undefined;
    const fixture = TestBed.createComponent(UsersPage);
    const users = fixture.componentInstance;
    users.open.set(profile('someone-else'));
    users.profileRole.set('ROLE_STAFF');
    users.chosen.set(['ROLE_RECEPTION']);
    fixture.detectChanges();
    setRoles.mockClear();

    const submit = new Event('submit', { cancelable: true });
    fixture.nativeElement.querySelector('form.roles-form').dispatchEvent(submit);

    expect(submit.defaultPrevented).toBe(true);
    expect(setRoles).toHaveBeenCalledWith('someone-else', { profileRole: 'ROLE_STAFF', permissions: ['ROLE_RECEPTION'] });
    proto.close = had;
  });

  // #245: two columns, never one mixed "Roles".
  it('tells the profile role apart from the permissions, and an account with none of either', () => {
    expect(page.profileOf(profile('a')).role).toBe('ROLE_STAFF');
    expect(page.permissionsOf(profile('a')).map((m) => m.role)).toEqual(['ROLE_ADMIN']);
    const nobody = { ...profile('b'), roles: ['ROLE_UNASSIGNED'] } as DirectoryEntry;
    expect(page.profileOf(nobody).role).toBe('ROLE_UNASSIGNED');
    expect(page.permissionsOf(nobody)).toEqual([]);
  });

  it('shortens an address to its local part, and shows it whole when asked', () => {
    const user = profile('ana.ruiz');
    expect(page.short('ana.ruiz@konradlorenz.edu.co')).toBe('ana.ruiz@…');
    page.toggleEmail(user);
    expect(page.expanded()).toEqual(['ana.ruiz']);
    page.toggleEmail(user);
    expect(page.expanded()).toEqual([]);
  });

  describe('bulk', () => {
    const student = { ...profile('s'), roles: ['ROLE_STUDENT'] } as DirectoryEntry;
    const receptionist = { ...profile('r'), roles: ['ROLE_STAFF', 'ROLE_RECEPTION'] } as DirectoryEntry;
    const admin = { ...profile('a'), roles: ['ROLE_STAFF', 'ROLE_ADMIN'] } as DirectoryEntry;
    const nobody = { ...profile('n'), roles: ['ROLE_UNASSIGNED'] } as DirectoryEntry;
    const me = profile('me');

    beforeEach(() => {
      page.result.set({ content: [student, receptionist, admin, nobody, me], page: 0, size: 20, totalElements: 5, totalPages: 1, first: true, last: true });
      setRoles.mockClear();
      deleteAccount.mockClear();
    });

    it('never selects your own account, not even with select-all', () => {
      page.toggleSelect(me);
      expect(page.selected()).toEqual([]);
      page.toggleAll();
      expect(page.selected()).toEqual(['s', 'r', 'a', 'n']);
      expect(page.allSelected()).toBe(true);
      page.toggleAll();
      expect(page.selected()).toEqual([]);
    });

    it('grants a permission to those without it, and leaves alone those with it or with no profile', () => {
      page.toggleAll();
      page.bulkKind.set('grant');
      page.bulkPermission.set('ROLE_RECEPTION');
      page.runBulk('grant');

      expect(setRoles).toHaveBeenCalledWith('s', { profileRole: 'ROLE_STUDENT', permissions: ['ROLE_RECEPTION'] });
      expect(setRoles).toHaveBeenCalledWith('a', { profileRole: 'ROLE_STAFF', permissions: ['ROLE_ADMIN', 'ROLE_RECEPTION'] });
      expect(setRoles).toHaveBeenCalledTimes(2);
      expect(page.bulkOutcome()).toEqual({ done: 2, skipped: 2, failed: 0 });
      expect(page.selected()).toEqual([]);
    });

    it('takes a permission away only from those holding it', () => {
      page.toggleAll();
      page.runBulk('revoke');
      expect(setRoles).toHaveBeenCalledWith('r', { profileRole: 'ROLE_STAFF', permissions: [] });
      expect(setRoles).toHaveBeenCalledTimes(1);
    });

    it('sets the profile, keeping each account its permissions', () => {
      page.toggleAll();
      page.bulkProfile.set('ROLE_PROFESSOR');
      page.runBulk('profile');
      expect(setRoles).toHaveBeenCalledWith('r', { profileRole: 'ROLE_PROFESSOR', permissions: ['ROLE_RECEPTION'] });
      expect(setRoles).toHaveBeenCalledWith('n', { profileRole: 'ROLE_PROFESSOR', permissions: [] });
      expect(setRoles).toHaveBeenCalledTimes(4);
    });

    it('deletes everybody selected but an administrator, after a dialog with the count', () => {
      page.toggleAll();
      page.bulkKind.set('delete');
      page.askBulk();
      expect(page.confirming()?.action).toContain('4');
      expect(deleteAccount).not.toHaveBeenCalled();

      page.confirmYes();
      expect(deleteAccount.mock.calls.map((call) => (call as unknown[])[0])).toEqual(['s', 'r', 'n']);
      expect(page.bulkOutcome()).toEqual({ done: 3, skipped: 1, failed: 0 });
    });
  });
  // #285: temporary passwords belong to local sign-in, which answers 404 wherever it is off.
  describe('password actions follow GET /auth/sign-in-options', () => {
    const shows = async (answer: () => Promise<SignInOptions>) => {
      options.mockImplementation(answer);
      const proto = HTMLDialogElement.prototype as { close?: () => void };
      proto.close ??= () => undefined;
      const fixture = TestBed.createComponent(UsersPage);
      fixture.componentInstance.open.set(profile('someone-else'));
      await fixture.whenStable();
      fixture.detectChanges();
      const text = (fixture.nativeElement as HTMLElement).textContent ?? '';
      return { text, passwords: fixture.componentInstance.passwords() };
    };

    it('offers them when local sign-in is on', async () => {
      const { text, passwords } = await shows(() => Promise.resolve({ microsoft: null, localSignIn: true }));
      expect(passwords).toBe(true);
      expect(text).toContain('Temporary password');
      expect(text).toContain('Create an account');
    });

    it('hides them when local sign-in is off', async () => {
      const { text, passwords } = await shows(() => Promise.resolve({ microsoft: { authority: 'https://a.example', clientId: 'c' }, localSignIn: false }));
      expect(passwords).toBe(false);
      expect(text).not.toContain('Temporary password');
      expect(text).not.toContain('Create an account');
      expect(text).toContain('Deactivate');
    });

    it('hides them when the answer could not be read', async () => {
      const { text, passwords } = await shows(() => Promise.reject(new Error('down')));
      expect(passwords).toBe(false);
      expect(text).not.toContain('Temporary password');
      expect(text).not.toContain('Create an account');
    });
  });
});
