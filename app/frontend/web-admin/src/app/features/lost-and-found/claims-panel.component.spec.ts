import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it, vi } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { ClaimsPanelComponent } from './claims-panel.component';

const claim = (id: string, status = 'PENDING') => ({
  id,
  status,
  claimDescription: 'Es mío, un llavero azul con tres llaves y un muñeco verde.',
  claimantId: '8e1c4f27-90ab-4d3e-b5f6-1a2b3c4d5e6f',
  claimantEmail: 'pepito.perez@konradlorenz.edu.co',
  item: {
    id: 'item-' + id,
    status: 'IN_STORAGE',
    categoryCode: 'KEYS',
    categoryName: 'Llaves',
    description: 'Llavero azul con tres llaves y un muñeco de goma.',
    place: { buildingCode: 'EC', buildingName: 'Edificio Central', floorName: 'Piso 2' },
    foundAt: '2026-12-22T19:35:00Z',
    handedInBy: '3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73',
    handedInByEmail: 'lucia.torres@konradlorenz.edu.co',
    handedInAt: '2026-12-22T19:41:07Z',
    pendingClaims: 1,
  },
  rejectionReason: null,
  createdAt: '2026-12-23T13:02:44Z',
  updatedAt: '2026-12-23T13:02:44Z',
});

const err = (status: number, message = 'm') => ({ body: { timestamp: 't', status, error: 'e', message, path: '/p' }, opts: { status, statusText: 'x' } });

function open(first = [claim('c1')]) {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception`;
  const fixture = TestBed.createComponent(ClaimsPanelComponent);
  const decided = vi.fn();
  fixture.componentInstance.decided.subscribe(decided);
  fixture.detectChanges();
  http.expectOne((r) => r.url === `${base}/claims`).flush({ items: first, nextCursor: null });
  fixture.detectChanges();
  const el = fixture.nativeElement as HTMLElement;
  const button = (text: string) => [...el.querySelectorAll('button')].find((b) => b.textContent?.trim() === text)!;
  const list = () => http.expectOne((r) => r.url === `${base}/claims`);
  return { fixture, http, base, el, button, decided, list };
}

describe('ClaimsPanelComponent', () => {
  it('shows the owner\'s description beside the object\'s, and the e-mail to compare with the card', () => {
    const { el } = open();
    const sides = [...el.querySelectorAll('.compare .side')].map((s) => s.textContent ?? '');
    expect(sides[0]).toContain('What the claimant says');
    expect(sides[0]).toContain('un muñeco verde');
    expect(sides[1]).toContain('What was handed in');
    expect(sides[1]).toContain('muñeco de goma');
    expect(el.textContent).toContain('pepito.perez@konradlorenz.edu.co');
    expect(el.textContent).toContain('Compare it with the identity card.');
  });

  it('confirms in one click, tells the object list to read itself again, and drops the claim from the queue', () => {
    const { fixture, http, base, el, button, decided } = open();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).flush(claim('c1', 'CONFIRMED'));
    fixture.detectChanges();
    expect(decided).toHaveBeenCalledOnce();
    expect(el.querySelector('.claim')).toBeNull();
    expect(el.textContent).toContain('Claim confirmed.');
  });

  it('sends one decision for a double click', () => {
    const { http, base, button } = open();
    button('Confirm').click();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`);
  });

  it('says to whom a reason is shown before it is written, differently for a rejection and a release', () => {
    const one = open();
    one.button('Reject').click();
    one.fixture.detectChanges();
    expect(one.el.querySelector('.reason')?.textContent).toContain('The person who claims is only told the claim was rejected, and nothing more.');
    TestBed.resetTestingModule();
    const two = open([claim('c2', 'CONFIRMED')]);
    two.button('Release').click();
    two.fixture.detectChanges();
    expect(two.el.querySelector('.reason')?.textContent).toContain('The person who claims is told the claim was cancelled, and not why.');
  });

  it('does not send a reason that is too short once trimmed, and says so where the person is', () => {
    const { fixture, http, base, el, button } = open();
    button('Reject').click();
    fixture.detectChanges();
    const box = el.querySelector<HTMLTextAreaElement>('textarea')!;
    box.value = '  no  ';
    box.dispatchEvent(new Event('input'));
    el.querySelector('form')!.dispatchEvent(new Event('submit'));
    fixture.detectChanges();
    http.expectNone(`${base}/claims/c1/reject`);
    expect(el.querySelector('textarea')?.getAttribute('aria-invalid')).toBe('true');
    expect(el.querySelector('.reason [role=alert]')?.textContent).toContain('at least 5');
  });

  it('rejects with the trimmed reason in the body', () => {
    const { fixture, http, base, el, button } = open();
    button('Reject').click();
    fixture.detectChanges();
    const box = el.querySelector<HTMLTextAreaElement>('textarea')!;
    box.value = '  Dice azul y es negro.  ';
    box.dispatchEvent(new Event('input'));
    el.querySelector('form')!.dispatchEvent(new Event('submit'));
    const request = http.expectOne(`${base}/claims/c1/reject`);
    expect(request.request.body).toEqual({ reason: 'Dice azul y es negro.' });
  });

  it('on a 409 does not name a cause, reads the list again and shows the new state, not the old one', () => {
    const { fixture, http, base, el, button, list } = open();
    button('Confirm').click();
    const e = err(409, 'Esta acción no es posible en el estado actual.');
    http.expectOne(`${base}/claims/c1/confirm`).flush(e.body, e.opts);
    list().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    const alert = el.querySelector('[role=alert]')?.textContent ?? '';
    expect(alert).toContain('somebody else already decided');
    expect(alert).toContain('your own claim');
    expect(el.querySelector('.claim')).toBeNull();
  });

  it('when the answer never comes, reads first and says the claim is still pending, so it was not done', () => {
    const { fixture, http, base, el, button, list } = open();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).error(new ProgressEvent('error'));
    list().flush({ items: [claim('c1')], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('so it was not done');
    expect(el.querySelector('[role=alert]')?.textContent).not.toContain('The service is off');
  });

  it('when the answer never comes and the claim has left the queue, says it was applied, by you or by somebody else', () => {
    const { fixture, http, base, el, button, list } = open();
    button('Confirm').click();
    const e = err(500);
    http.expectOne(`${base}/claims/c1/confirm`).flush(e.body, e.opts);
    list().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('the decision was applied');
  });

  it('when it cannot even read the list after a lost answer, says it does not know', () => {
    const { fixture, http, base, el, button, list } = open();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).error(new ProgressEvent('error'));
    list().error(new ProgressEvent('error'));
    fixture.detectChanges();
    expect(el.textContent).toContain('we do not know if it was done');
  });

  it('shows a 403 on a decision without naming a cause', () => {
    const { fixture, http, base, el, button } = open();
    button('Confirm').click();
    const e = err(403, 'No tienes permiso para esto.');
    http.expectOne(`${base}/claims/c1/confirm`).flush(e.body, e.opts);
    fixture.detectChanges();
    expect(el.querySelector('.claim [role=alert]')?.textContent).toBe('This account may not do that.');
  });

  it('keeps the claims read when a later page fails, and asks for that page again with the same cursor', () => {
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    const http = TestBed.inject(HttpTestingController);
    const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception/claims`;
    const fixture = TestBed.createComponent(ClaimsPanelComponent);
    fixture.detectChanges();
    http.expectOne((r) => r.url === base).flush({ items: [claim('c1')], nextCursor: 'k1' });
    fixture.detectChanges();
    const el = fixture.nativeElement as HTMLElement;
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Show more'))!.click();
    const e = err(502);
    http.expectOne((r) => r.url === base).flush(e.body, e.opts);
    fixture.detectChanges();
    expect(el.querySelectorAll('.claim').length).toBe(1);
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Try again'))!.click();
    expect(http.expectOne((r) => r.url === base).request.params.get('cursor')).toBe('k1');
  });
});
