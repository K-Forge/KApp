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
  /** The panel already on the confirmed list, with the delivery of `c2` open and its code field showing. */
  function atDelivery(items = [claim('c2', 'CONFIRMED'), claim('c3', 'CONFIRMED')]) {
    const o = open(items.map((c) => ({ ...c, status: 'CONFIRMED' })));
    o.el.querySelector<HTMLButtonElement>(`#act-deliver-${items[0].id}`)!.click();
    o.fixture.detectChanges();
    [...o.el.querySelectorAll('button')].find((b) => b.textContent?.includes('It matches'))!.click();
    o.fixture.detectChanges();
    const send = (code = '6BTH4WNC') => {
      const input = o.el.querySelector<HTMLInputElement>('input.code-input')!;
      input.value = code;
      input.dispatchEvent(new Event('input'));
      o.el.querySelector('form')!.dispatchEvent(new Event('submit'));
      o.fixture.detectChanges();
    };
    return { ...o, send };
  }

  const delivery = (claimId: string, email = 'pepito.perez@konradlorenz.edu.co') => ({
    message: 'Entrega confirmada',
    claimId,
    claimantEmail: email,
    item: { ...claim(claimId).item, status: 'DELIVERED', categoryName: 'Termo', description: 'Termo negro de acero.' },
    deliveredAt: '2026-12-23T17:09:30Z',
  });

  it('shows what to hand over when the delivery closes, and reads the list again', () => {
    const { fixture, http, base, el, send, list } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).flush(delivery('c2'));
    fixture.detectChanges();
    const result = el.querySelector('.result')?.textContent ?? '';
    expect(result).toContain('Delivery confirmed');
    expect(result).toContain('Termo negro de acero.');
    expect(result).not.toContain('Attention');
    list().flush({ items: [claim('c3', 'CONFIRMED')], nextCursor: null });
  });

  it('when the code closed another claim, says it in a warning that is not green, and never says the chosen one was delivered', () => {
    const { fixture, http, base, el, send } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).flush(delivery('c3', 'otra.persona@konradlorenz.edu.co'));
    fixture.detectChanges();
    const card = el.querySelector('.mismatch[role=alert]')?.textContent ?? '';
    expect(card).toContain('Do not hand over anything yet');
    expect(card).toContain('This code was for the claim of otra.persona@konradlorenz.edu.co');
    expect(card).toContain('keep it and tell whoever administers the portal');
    expect(card).toContain('still not delivered');
    expect(card).toContain('Termo negro de acero.');
    expect(el.querySelector('.result')).toBeNull();
    expect(el.textContent).not.toContain('Delivery confirmed');
    // The e-mail that was chosen is not said to be delivered in any text of the result or the notices.
    const said = [card, ...[...el.querySelectorAll('[role=status], .notice')].map((n) => n.textContent ?? '')].join(' ');
    expect(said).not.toContain('pepito.perez@konradlorenz.edu.co');
    expect(el.querySelector('.notice')).toBeNull();
  });

  it('locks every delivery form when the desk is locked, for the seconds the server gave', () => {
    const { fixture, http, base, el, send } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).flush(
      { timestamp: 't', status: 429, error: 'e', message: 'm', path: '/p' },
      { status: 429, statusText: 'x', headers: { 'Retry-After': '540' } },
    );
    fixture.detectChanges();
    expect(el.querySelector('app-delivery-form .problem')?.textContent).toContain('9 min');
    expect(el.querySelector('app-delivery-form button[type=submit]')?.getAttribute('aria-disabled')).toBe('true');
    // The countdown is in no live region.
    expect([...el.querySelectorAll('[role=alert]')].map((n) => n.textContent).join('')).not.toContain('min');
  });

  it('clears the green notice of the last delivery when another one starts', () => {
    const { fixture, http, base, el, send, list } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).flush(delivery('c2'));
    list().flush({ items: [claim('c3', 'CONFIRMED')], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('.notice')).not.toBeNull();
    el.querySelector<HTMLButtonElement>('#act-deliver-c3')!.click();
    fixture.detectChanges();
    expect(el.querySelector('.notice')).toBeNull();
  });

  it('when a delivery\'s answer is lost, does not say it failed nor ask for another code before reading the list', () => {
    const { fixture, http, base, el, send, list } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).error(new ProgressEvent('error'));
    fixture.detectChanges();
    expect(el.textContent).not.toContain('could not be done');
    list().flush({ items: [claim('c3', 'CONFIRMED')], nextCursor: null });
    fixture.detectChanges();
    const alert = el.querySelector('p.problem[role=alert]')?.textContent ?? '';
    expect(alert).toContain('may already have been handed over');
    expect(alert).toContain('before asking for another code');
  });

  it('says the object was not handed over only when the claim is still on the confirmed list', () => {
    const { fixture, http, base, el, send, list } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).error(new ProgressEvent('error'));
    list().flush({ items: [claim('c2', 'CONFIRMED'), claim('c3', 'CONFIRMED')], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('p.problem[role=alert]')?.textContent).toContain('so the object was not handed over');
  });

  it('does not know whether it was handed over when the claim is off a newest-first page that has more', () => {
    const { fixture, http, base, el, send, list } = atDelivery();
    send();
    http.expectOne(`${base}/deliveries`).error(new ProgressEvent('error'));
    list().flush({ items: [claim('c9', 'CONFIRMED')], nextCursor: 'older' });
    fixture.detectChanges();
    expect(el.querySelector('p.problem[role=alert]')?.textContent).toContain('we do not know if the object was handed over');
  });

  /** The panel on the confirmed list (two claims), the delivery of the first one open on its code step. */
  function atConfirmed(next: string | null = null) {
    const o = open([]);
    const filter = o.el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'CONFIRMED';
    filter.dispatchEvent(new Event('change'));
    o.http.expectOne((r) => r.url === `${o.base}/claims`).flush({
      items: [
        { ...claim('c2', 'CONFIRMED'), claimantEmail: 'ana.gomez@konradlorenz.edu.co' },
        { ...claim('c3', 'CONFIRMED'), claimantEmail: 'luis.rojas@konradlorenz.edu.co' },
      ],
      nextCursor: next,
    });
    o.fixture.detectChanges();
    const type = (text: string) => {
      const box = o.el.querySelector<HTMLInputElement>('#claims-email-filter')!;
      box.value = text;
      box.dispatchEvent(new Event('input'));
      o.fixture.detectChanges();
    };
    const rows = () => [...o.el.querySelectorAll('.claim')].map((r) => r.textContent ?? '');
    const startFirst = () => {
      o.el.querySelector<HTMLButtonElement>('#act-deliver-c2')!.click();
      o.fixture.detectChanges();
      [...o.el.querySelectorAll('button')].find((b) => b.textContent?.includes('It matches'))!.click();
      o.fixture.detectChanges();
      const input = o.el.querySelector<HTMLInputElement>('input.code-input')!;
      input.value = '6BTH4WNC';
      input.dispatchEvent(new Event('input'));
      o.el.querySelector('form')!.dispatchEvent(new Event('submit'));
      o.fixture.detectChanges();
    };
    return { ...o, type, rows, startFirst };
  }

  it('finds the claim to deliver by the e-mail typed, among those already read', () => {
    const { el, type, rows } = atConfirmed();
    expect(el.querySelector('label[for=claims-email-filter]')?.textContent).not.toContain('{{');
    expect(rows()).toHaveLength(2);
    type('LUIS');
    expect(rows()).toHaveLength(1);
    expect(rows()[0]).toContain('luis.rojas@konradlorenz.edu.co');
    type('');
    expect(rows()).toHaveLength(2);
  });

  it('with nothing matching, says so only of what was read and offers the next page when there is one', () => {
    const { el, type, rows } = atConfirmed('older');
    type('zzz');
    expect(rows()).toHaveLength(0);
    expect(el.textContent).toContain('No claim read so far matches that e-mail.');
    expect([...el.querySelectorAll('button')].some((b) => b.textContent?.trim() === 'Show more')).toBe(true);
  });

  it('shows the answer of a delivery sent before the form was cancelled: Cancel does nothing while the request is out', () => {
    const { fixture, http, base, el, startFirst } = atConfirmed();
    startFirst();
    [...el.querySelectorAll('app-delivery-form button')].find((b) => b.textContent?.includes('Cancel'))!.dispatchEvent(new Event('click'));
    fixture.detectChanges();
    expect(el.querySelector('app-delivery-form')).not.toBeNull();
    const request = http.expectOne(`${base}/deliveries`);
    expect(request.cancelled).toBe(false);
    request.flush(delivery('c2', 'ana.gomez@konradlorenz.edu.co'));
    fixture.detectChanges();
    expect(el.querySelector('.result')?.textContent).toContain('Delivery confirmed');
  });

  it('shows the answer when it arrives after the filter was changed', () => {
    const { fixture, http, base, el, startFirst } = atConfirmed();
    startFirst();
    const request = http.expectOne(`${base}/deliveries`);
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'PENDING';
    filter.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('app-delivery-form')).toBeNull();
    expect(request.cancelled).toBe(false);
    request.flush(delivery('c2', 'ana.gomez@konradlorenz.edu.co'));
    fixture.detectChanges();
    expect(el.querySelector('.result')?.textContent).toContain('Delivery confirmed');
    http.match((r) => r.url === `${base}/claims`).forEach((r) => r.flush({ items: [], nextCursor: null }));
  });

  it('says in the panel, naming the claim, that nothing was delivered when a refusal arrives after the form is gone', () => {
    const { fixture, http, base, el, startFirst } = atConfirmed();
    startFirst();
    const request = http.expectOne(`${base}/deliveries`);
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'PENDING';
    filter.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    request.flush({ timestamp: 't', status: 403, error: 'e', message: 'm', path: '/p' }, { status: 403, statusText: 'Forbidden' });
    fixture.detectChanges();
    const text = el.querySelector('section > p.problem[role=alert]')?.textContent ?? '';
    expect(text).toContain('was not made');
    expect(text).toContain('ana.gomez@konradlorenz.edu.co');
    expect(text).toContain('The code is not valid');
  });

  it('shows the answer when it arrives after the e-mail typed left the claim out of the list', () => {
    const { fixture, http, base, el, startFirst, type } = atConfirmed();
    startFirst();
    const request = http.expectOne(`${base}/deliveries`);
    type('luis');
    expect(el.querySelector('app-delivery-form')).toBeNull();
    expect(request.cancelled).toBe(false);
    request.flush(delivery('c2', 'ana.gomez@konradlorenz.edu.co'));
    fixture.detectChanges();
    expect(el.querySelector('.result')?.textContent).toContain('Delivery confirmed');
    http.match((r) => r.url === `${base}/claims`).forEach((r) => r.flush({ items: [], nextCursor: null }));
  });

  it('shows the answer when it arrives after a refresh that no longer brings the claim', () => {
    const { fixture, http, base, el, startFirst } = atConfirmed();
    startFirst();
    const request = http.expectOne(`${base}/deliveries`);
    [...el.querySelectorAll('button')].find((b) => b.textContent?.trim() === 'Refresh')!.click();
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [{ ...claim('c3', 'CONFIRMED') }], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('app-delivery-form')).toBeNull();
    expect(request.cancelled).toBe(false);
    request.flush(delivery('c2', 'ana.gomez@konradlorenz.edu.co'));
    fixture.detectChanges();
    expect(el.querySelector('.result')?.textContent).toContain('Delivery confirmed');
    http.match((r) => r.url === `${base}/claims`).forEach((r) => r.flush({ items: [], nextCursor: null }));
  });

  it('keeps the filter a decision was taken in: a late answer after switching lists does not drop a claim from the other list', () => {
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    const http = TestBed.inject(HttpTestingController);
    const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception`;
    const fixture = TestBed.createComponent(ClaimsPanelComponent);
    fixture.detectChanges();
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [claim('c1')], nextCursor: null });
    fixture.detectChanges();
    const el = fixture.nativeElement as HTMLElement;
    el.querySelector<HTMLButtonElement>('#act-confirm-c1')!.click();
    const confirm = http.expectOne(`${base}/claims/c1/confirm`);
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'CONFIRMED';
    filter.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [claim('c1', 'CONFIRMED')], nextCursor: null });
    fixture.detectChanges();
    confirm.flush(claim('c1', 'CONFIRMED'));
    fixture.detectChanges();
    // c1 is on the confirmed list the person is looking at: the answer was about the other list.
    expect(el.querySelector('.claim')).not.toBeNull();
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [claim('c1', 'CONFIRMED')], nextCursor: null });
  });

  it('says it could not check, not "no longer in this list", when a lost answer belongs to the list that was left', () => {
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    const http = TestBed.inject(HttpTestingController);
    const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception`;
    const fixture = TestBed.createComponent(ClaimsPanelComponent);
    fixture.detectChanges();
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [claim('c1')], nextCursor: null });
    fixture.detectChanges();
    const el = fixture.nativeElement as HTMLElement;
    el.querySelector<HTMLButtonElement>('#act-confirm-c1')!.click();
    const confirm = http.expectOne(`${base}/claims/c1/confirm`);
    const filter = el.querySelector<HTMLSelectElement>('#claims-filter')!;
    filter.value = 'CONFIRMED';
    filter.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [], nextCursor: null });
    confirm.error(new ProgressEvent('error'));
    http.expectOne((r) => r.url === `${base}/claims`).flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    const text = el.querySelector('p.problem[role=alert]')?.textContent ?? '';
    expect(text).toContain('The list was changed before we could check it');
    expect(text).not.toContain('no longer in this list');
  });
});
