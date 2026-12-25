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
    expect(el.textContent).not.toContain('Compare it with the identity card.');
  });

  it('asks to compare with the identity card only for a confirmed claim, when the person is at the desk', () => {
    const { el } = open([claim('c9', 'CONFIRMED')]);
    expect(el.textContent).toContain('Compare it with the identity card.');
  });

  it('confirms in one click, tells the object list to read itself again, and drops the claim from the queue', () => {
    const { fixture, http, base, el, button, decided } = open();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).flush(claim('c1', 'CONFIRMED'));
    fixture.detectChanges();
    expect(decided).toHaveBeenCalledOnce();
    expect(el.querySelector('.claim')).toBeNull();
    expect(el.textContent).toContain('Claim confirmed: Llaves');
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
    expect(el.querySelector('[role=alert]')?.textContent).toContain('may have been your decision, somebody else');
    expect(el.querySelector('[role=alert]')?.textContent).not.toContain('was applied');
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
  it('names the claim in what it says after a decision, and gives each button its own name', () => {
    const { fixture, http, base, el, button } = open();
    const label = el.querySelector('#act-confirm-c1')?.getAttribute('aria-label');
    expect(label).toContain('Llaves');
    expect(label).toContain('pepito.perez@konradlorenz.edu.co');
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).flush(claim('c1', 'CONFIRMED'));
    fixture.detectChanges();
    expect(el.querySelector('.notice')?.textContent).toContain('Llaves (pepito.perez@konradlorenz.edu.co)');
  });

  it('does not say it read the list again on a 409 until it has, and says so if it could not', () => {
    const { fixture, http, base, el, button, list } = open();
    button('Confirm').click();
    const e = err(409);
    http.expectOne(`${base}/claims/c1/confirm`).flush(e.body, e.opts);
    fixture.detectChanges();
    expect(el.textContent).not.toContain('We read the list again');
    list().error(new ProgressEvent('error'));
    fixture.detectChanges();
    expect(el.querySelector('p.problem[role=alert]')?.textContent).toContain('We could not read the list again');
  });

  it('does not take a claim missing from the newest-first page for a gone one: with more pages, it does not know', () => {
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    const http = TestBed.inject(HttpTestingController);
    const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception/claims`;
    const fixture = TestBed.createComponent(ClaimsPanelComponent);
    fixture.detectChanges();
    http.expectOne((r) => r.url === base).flush({ items: [claim('c1')], nextCursor: null });
    fixture.detectChanges();
    const el = fixture.nativeElement as HTMLElement;
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'CONFIRMED';
    filter.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === base).flush({ items: [claim('c2', 'CONFIRMED')], nextCursor: null });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.trim() === 'Release')!.click();
    fixture.detectChanges();
    el.querySelector<HTMLTextAreaElement>('textarea')!.value = 'No vino en una semana.';
    el.querySelector<HTMLTextAreaElement>('textarea')!.dispatchEvent(new Event('input'));
    el.querySelector('form')!.dispatchEvent(new Event('submit'));
    http.expectOne(`${base}/c2/release`.replace('/claims', '/claims')).error(new ProgressEvent('error'));
    // A newer confirmation pushed c2 off the first page of the newest-first list.
    http.expectOne((r) => r.url === base).flush({ items: [claim('c3', 'CONFIRMED')], nextCursor: 'older' });
    fixture.detectChanges();
    const text = el.querySelector('p.problem[role=alert]')?.textContent ?? '';
    expect(text).toContain('so we do not know if it was done');
    expect(text).not.toContain('no longer in this list');
  });

  it('reads once more when a decision lands while a read is out, so the stale list cannot bring the claim back', () => {
    const { fixture, http, base, el, button, list } = open([claim('c1'), claim('c2')]);
    [...el.querySelectorAll('button')].find((b) => b.textContent?.trim() === 'Refresh')!.click();
    const stale = list();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).flush(claim('c1', 'CONFIRMED'));
    stale.flush({ items: [claim('c1'), claim('c2')], nextCursor: null });
    // The stale list is not shown as the truth: it is read again.
    list().flush({ items: [claim('c2')], nextCursor: null });
    fixture.detectChanges();
    expect([...el.querySelectorAll('.claim')].length).toBe(1);
    expect(el.querySelector('#act-confirm-c1')).toBeNull();
  });

  it('tells each person when two decisions lose their answers at the same time', () => {
    const { fixture, http, base, el } = open([claim('c1'), claim('c2')]);
    const click = (id: string) => el.querySelector<HTMLButtonElement>(`#act-confirm-${id}`)!.click();
    click('c1');
    click('c2');
    http.expectOne(`${base}/claims/c1/confirm`).error(new ProgressEvent('error'));
    http.expectOne(`${base}/claims/c2/confirm`).error(new ProgressEvent('error'));
    // Each lost answer started a read; the later one is the one that counts, the earlier is superseded.
    for (const read of http.match((r) => r.url === `${base}/claims`)) read.flush({ items: [claim('c1'), claim('c2')], nextCursor: null });
    fixture.detectChanges();
    const alerts = [...el.querySelectorAll('p.problem[role=alert]')].map((a) => a.textContent ?? '');
    expect(alerts.length).toBe(2);
    expect(alerts.every((a) => a.includes('so it was not done'))).toBe(true);
  });

  it('says it could not check, instead of staying silent, when the filter changes after a lost answer', () => {
    const { fixture, http, base, el, button } = open();
    button('Confirm').click();
    http.expectOne(`${base}/claims/c1/confirm`).error(new ProgressEvent('error'));
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'CONFIRMED';
    filter.dispatchEvent(new Event('change'));
    for (const read of http.match((r) => r.url === `${base}/claims`)) read.flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('p.problem[role=alert]')?.textContent).toContain('The list was changed before we could check it');
  });

  it('puts the focus back on the button that opened the reason form when it is cancelled', async () => {
    const { fixture, el, button } = open();
    button('Reject').click();
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.trim() === 'Cancel')!.click();
    fixture.detectChanges();
    await new Promise((r) => setTimeout(r));
    expect(document.activeElement?.id).toBe('act-reject-c1');
  });
});
