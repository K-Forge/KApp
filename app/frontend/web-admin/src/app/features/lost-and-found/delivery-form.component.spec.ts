import { HttpHeaders, provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ClockService } from '../../core/clock/clock.service';
import { ApiConfigService } from '../../core/config/api-config.service';
import { DeliveryFormComponent } from './delivery-form.component';

const NOW = Date.parse('2026-12-23T17:00:00Z');
const CLAIM = {
  id: 'c1',
  status: 'CONFIRMED',
  claimDescription: 'x'.repeat(12),
  claimantId: 'u1',
  claimantEmail: 'pepito.perez@konradlorenz.edu.co',
  item: {} as never,
  rejectionReason: null,
  createdAt: 't',
  updatedAt: 't',
};
const CODE = '6BTH4WNC';

function open(lockedUntil: number | null = null) {
  const now = signal(NOW);
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting(), { provide: ClockService, useValue: { now: now.asReadonly() } }] });
  const http = TestBed.inject(HttpTestingController);
  const url = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception/deliveries`;
  const fixture = TestBed.createComponent(DeliveryFormComponent);
  fixture.componentRef.setInput('claim', CLAIM);
  fixture.componentRef.setInput('lockedUntil', lockedUntil);
  const events = { delivered: vi.fn(), lost: vi.fn(), conflict: vi.fn(), throttled: vi.fn() };
  fixture.componentInstance.delivered.subscribe(events.delivered);
  fixture.componentInstance.lost.subscribe(events.lost);
  fixture.componentInstance.conflict.subscribe(events.conflict);
  fixture.componentInstance.throttled.subscribe(events.throttled);
  fixture.detectChanges();
  const el = fixture.nativeElement as HTMLElement;
  const toCode = () => {
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('It matches'))!.click();
    fixture.detectChanges();
  };
  const type = (text: string) => {
    const input = el.querySelector<HTMLInputElement>('input')!;
    input.value = text;
    input.dispatchEvent(new Event('input'));
  };
  const send = () => {
    el.querySelector('form')!.dispatchEvent(new Event('submit'));
    fixture.detectChanges();
  };
  return { fixture, el, http, url, now, events, toCode, type, send };
}

const body = (status: number, message = 'm') => ({ timestamp: 't', status, error: 'e', message, path: '/p' });

describe('DeliveryFormComponent', () => {
  afterEach(() => vi.restoreAllMocks());

  it('shows the claimant\'s e-mail first, and no field for the code until it is checked against the card', () => {
    const { el, toCode } = open();
    expect(el.textContent).toContain('pepito.perez@konradlorenz.edu.co');
    expect(el.querySelector('input')).toBeNull();
    toCode();
    expect(el.querySelector('input')).not.toBeNull();
  });

  it('turns what is typed into the code\'s alphabet, and does not send a code that cannot be one', () => {
    const { fixture, el, http, url, toCode, type, send } = open();
    toCode();
    type('6bth 4wn-c');
    expect(el.querySelector('input')!.value).toBe(CODE);
    type('6BTH4W0C');
    send();
    http.expectNone(url);
    expect(el.querySelector('[role=alert]')?.textContent).toContain('That is not a code');
    fixture.detectChanges();
  });

  it('sends the code in the body only, empties the field whatever the answer, and keeps it out of everything else', () => {
    const logs = ['log', 'info', 'warn', 'error', 'debug'].map((m) => vi.spyOn(console, m as 'log').mockImplementation(() => undefined));
    const { fixture, el, http, url, events, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    const request = http.expectOne(url);
    expect(request.request.url).not.toContain(CODE);
    expect(request.request.body).toEqual({ code: CODE });
    expect(el.querySelector('input')!.value).toBe('');
    request.flush({ message: 'Entrega confirmada', claimId: 'c1', claimantEmail: CLAIM.claimantEmail, item: {}, deliveredAt: 't' });
    fixture.detectChanges();
    expect(events.delivered).toHaveBeenCalledOnce();
    expect(JSON.stringify({ ...localStorage, ...sessionStorage })).not.toContain(CODE);
    expect(location.href).not.toContain(CODE);
    expect(el.textContent).not.toContain(CODE);
    for (const log of logs) expect(JSON.stringify(log.mock.calls)).not.toContain(CODE);
  });

  it('gives a wrong, an expired and a used code one message that names none of them, and an empty field', () => {
    const { fixture, el, http, url, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    http.expectOne(url).flush(body(403, 'El código no es válido.'), { status: 403, statusText: 'Forbidden' });
    fixture.detectChanges();
    const text = el.querySelector('[role=alert]')?.textContent ?? '';
    expect(text).toContain('The code is not valid');
    expect(text).not.toMatch(/expired|already used|wrong code/i);
    expect(el.querySelector('input')!.value).toBe('');
  });

  it('sends one request for a double Enter', () => {
    const { http, url, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    type(CODE);
    send();
    http.expectOne(url);
  });

  it('on a 429 asks the desk to lock for the seconds the server gave', () => {
    const { http, url, events, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    http.expectOne(url).flush(body(429), { status: 429, statusText: 'Too Many Requests', headers: new HttpHeaders({ 'Retry-After': '540' }) });
    expect(events.throttled).toHaveBeenCalledWith(540);
  });

  it('while locked, counts down to the time the server gave, offers no retry, and sends nothing even for a right code', () => {
    const { fixture, el, http, url, now, toCode, type, send } = open(NOW + 540_000);
    toCode();
    expect(el.textContent).toContain('9 min');
    now.set(NOW + 300_000);
    fixture.detectChanges();
    expect(el.textContent).toContain('4 min');
    type(CODE);
    send();
    http.expectNone(url);
    expect(el.querySelector('button[type=submit]')?.getAttribute('aria-disabled')).toBe('true');
    // The countdown is not announced second by second: the live region only changes when the lock starts and ends.
    const status = el.querySelector('[role=status]')?.textContent;
    now.set(NOW + 301_000);
    fixture.detectChanges();
    expect(el.querySelector('[role=status]')?.textContent).toBe(status);
  });

  it('opens again when the lock ends, and says so once', () => {
    const { fixture, el, now, toCode } = open(NOW + 60_000);
    toCode();
    now.set(NOW + 61_000);
    fixture.detectChanges();
    expect(el.querySelector('[role=status]')?.textContent).toContain('open again');
    expect(el.querySelector('button[type=submit]')?.getAttribute('aria-disabled')).toBe('false');
  });

  it('when the answer never comes, says nothing failed and hands the question to the list', () => {
    const { fixture, el, http, url, events, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    http.expectOne(url).error(new ProgressEvent('error'));
    fixture.detectChanges();
    expect(events.lost).toHaveBeenCalledOnce();
    expect(el.querySelector('[role=alert]')).toBeNull();
  });

  it('on a busy 503 says nothing was spent and does not treat the delivery as lost', () => {
    const { fixture, el, http, url, events, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    http.expectOne(url).flush(body(503, 'Estamos atendiendo muchas solicitudes.'), { status: 503, statusText: 'x', headers: new HttpHeaders({ 'Retry-After': '1' }) });
    fixture.detectChanges();
    expect(events.lost).not.toHaveBeenCalled();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('Nothing was spent');
  });

  it('hands a 409 on up, without naming a cause', () => {
    const { http, url, events, toCode, type, send } = open();
    toCode();
    type(CODE);
    send();
    http.expectOne(url).flush(body(409), { status: 409, statusText: 'Conflict' });
    expect(events.conflict).toHaveBeenCalledOnce();
  });
});
