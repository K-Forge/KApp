import { Component } from '@angular/core';
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { Router, RouterOutlet, type Routes, provideRouter } from '@angular/router';
import { RouterTestingHarness } from '@angular/router/testing';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { routes } from '../../app.routes';
import { TokenStore } from '../../core/auth/token.store';
import { ApiConfigService } from '../../core/config/api-config.service';

/**
 * The whole path of the maintenance desk, from the address to the history, through the real route, its guards,
 * the page and the services, with only the API answered by hand. The portal has no browser tests in the repo
 * (and none is added for this), so this is the page as a whole under the test runner, not a browser.
 */
@Component({ template: '<router-outlet />', imports: [RouterOutlet] })
class Shell {}
@Component({ template: 'my token' })
class Blank {}

const SELF = '2b6d9e41-5c08-4a73-8f1e-7d3a0c4b9e62';
const AUTHOR = '5c0a7e19-4b83-4d26-a1f9-9e8d7c6b5a40';
const ID = 'c93e5d17-2a68-4b4f-8e01-7f6a9d3b2c85';

function token(roles: string[]): string {
  const part = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
  const now = Math.floor(Date.now() / 1000);
  return `${part({ alg: 'none', typ: 'JWT' })}.${part({ sub: SELF, email: 'mantenimiento@example.org', roles, iss: 'http://auth', iat: now, exp: now + 3600 })}.x`;
}

/** The real route of the desk, with the real guards, under a shell that only holds the outlet. */
function testRoutes(): Routes {
  const shell = routes.find((r) => r.path === '' && r.canActivate)!;
  const children = shell.children!.filter((c) => c.path === 'maintenance');
  return [
    { path: '', canActivate: shell.canActivate, canActivateChild: shell.canActivateChild, component: Shell, children: [...children, { path: 'my-token', component: Blank }] },
    { path: 'login', component: Blank },
  ];
}

const REPORT = {
  id: ID,
  status: 'REPORTED',
  categoryCode: 'ELEVATOR',
  categoryName: 'Ascensor',
  place: { buildingCode: 'EC', buildingName: 'Edificio Central', floorCode: 'P2', floorName: 'Piso 2', spaceCode: null, spaceName: null },
  reportedOn: '2026-12-22',
  reportedAt: '2026-12-22T13:20:00Z',
  statusChangedAt: '2026-12-22T13:20:00Z',
  affectedCount: 11,
  description: 'El ascensor grande se detiene entre el piso 2 y el 3.',
  dismissalReason: null,
  reportedById: AUTHOR,
  reportedByEmail: 'persona.demo@example.org',
};
const event = (n: number, type: string, actorId: string, from: string | null, to: string) => ({ id: `e${n}`, type, at: `2026-12-2${n}T10:00:00Z`, actorId, fromStatus: from, toStatus: to, reason: null });

describe('the maintenance desk, from the address to the history', () => {
  beforeEach(() => {
    localStorage.clear();
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter(testRoutes())] });
  });
  afterEach(() => localStorage.clear());

  it('lets maintenance open the queue, validate, start, resolve and read the history', async () => {
    TestBed.inject(TokenStore).set(token(['ROLE_MAINTENANCE']));
    const http = TestBed.inject(HttpTestingController);
    const api = `${TestBed.inject(ApiConfigService).baseUrl()}/api/damage-reports`;
    const harness = await RouterTestingHarness.create();
    await harness.navigateByUrl('/maintenance');
    await harness.fixture.whenStable();
    harness.detectChanges();
    expect(TestBed.inject(Router).url).toBe('/maintenance');

    http.expectOne(`${api}/categories`).flush({ items: [{ code: 'ELEVATOR', name: 'Ascensor' }] });
    harness.detectChanges();
    http.expectOne((r) => r.url.endsWith('/api/map/buildings')).flush([]);
    const queue = http.expectOne((r) => r.url === `${api}/maintenance/reports`);
    expect(queue.request.params.get('status')).toBe('REPORTED');
    queue.flush({ items: [REPORT], nextCursor: null });
    harness.detectChanges();
    const el = harness.fixture.nativeElement as HTMLElement;
    expect(el.textContent).toContain('Oldest first');

    const click = (text: string) => {
      Array.from(el.querySelectorAll<HTMLButtonElement>('button')).find((b) => b.textContent?.trim() === text)!.click();
      harness.detectChanges();
    };
    el.querySelector<HTMLButtonElement>('button[data-open]')!.click();
    harness.detectChanges();
    http.expectOne(`${api}/maintenance/reports/${ID}`).flush(REPORT);
    harness.detectChanges();
    expect(el.textContent).toContain('El ascensor grande se detiene');

    click('Validate');
    click('Yes, validate');
    http.expectOne(`${api}/maintenance/reports/${ID}/validate`).flush({ ...REPORT, status: 'VALIDATED', statusChangedAt: '2026-12-22T15:05:31Z' });
    harness.detectChanges();
    expect(el.querySelector('.report .badge')?.textContent?.trim()).toBe('Validated');

    click('Start the work');
    http.expectOne(`${api}/maintenance/reports/${ID}/start`).flush({ ...REPORT, status: 'IN_PROGRESS', statusChangedAt: '2026-12-23T09:00:00Z' });
    harness.detectChanges();
    expect(el.querySelector('.report .badge')?.textContent?.trim()).toBe('In progress');

    click('Mark as resolved');
    click('Yes, it is resolved');
    http.expectOne(`${api}/maintenance/reports/${ID}/resolve`).flush({ ...REPORT, status: 'RESOLVED', statusChangedAt: '2026-12-24T09:00:00Z' });
    harness.detectChanges();
    expect(el.querySelector('.report .badge')?.textContent?.trim()).toBe('Resolved');
    expect(el.textContent).toContain('nothing left to do');

    click('See the history');
    http.expectOne(`${api}/maintenance/reports/${ID}/history`).flush({
      reportId: ID,
      events: [
        event(2, 'REPORTED', AUTHOR, null, 'REPORTED'),
        event(3, 'VALIDATED', SELF, 'REPORTED', 'VALIDATED'),
        event(4, 'STARTED', SELF, 'VALIDATED', 'IN_PROGRESS'),
        event(5, 'RESOLVED', SELF, 'IN_PROGRESS', 'RESOLVED'),
      ],
    });
    harness.detectChanges();
    const steps = Array.from(el.querySelectorAll('.history li')).map((li) => li.textContent ?? '');
    expect(steps.length).toBe(4);
    expect(steps[0]).toContain('Whoever sent the report');
    expect(steps[3]).toContain('Resolved');
    expect(steps[3]).toContain('You');
    http.verify();
  });

  it('does not let an administrator without the maintenance role in, and asks the damage reports nothing', async () => {
    TestBed.inject(TokenStore).set(token(['ROLE_ADMIN']));
    const http = TestBed.inject(HttpTestingController);
    const harness = await RouterTestingHarness.create();
    await harness.navigateByUrl('/maintenance');
    expect(TestBed.inject(Router).url).toBe('/my-token');
    http.expectNone((r) => r.url.includes('/api/damage-reports'));
  });

  it('does not let somebody who is not signed in in either', async () => {
    const harness = await RouterTestingHarness.create();
    await harness.navigateByUrl('/maintenance');
    expect(TestBed.inject(Router).url).toContain('/login');
  });
});
