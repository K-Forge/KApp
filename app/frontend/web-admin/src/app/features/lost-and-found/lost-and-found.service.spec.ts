import { HttpHeaders, provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { AppHttpError } from '../../core/http/api-http-error';
import { deskProblem } from './desk-problem';
import { LostAndFoundService } from './lost-and-found.service';

function setup() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const base = TestBed.inject(ApiConfigService).baseUrl();
  return { service: TestBed.inject(LostAndFoundService), http: TestBed.inject(HttpTestingController), base };
}

const body = (status: number, message: string) => ({ timestamp: 't', status, error: 'e', message, path: '/p' });

describe('LostAndFoundService', () => {
  it('asks for a hand-in code with a POST and keeps nothing in the address', () => {
    const { service, http, base } = setup();
    let code = '';
    service.issueHandInCode().subscribe((answer) => (code = answer.code));
    const request = http.expectOne(`${base}/api/lost-and-found/reception/handin-codes`);
    expect(request.request.method).toBe('POST');
    expect(request.request.body).toBeNull();
    request.flush({ code: 'K7QM2XRP', expiresAt: '2026-12-22T19:55:00Z' });
    expect(code).toBe('K7QM2XRP');
    http.verify();
  });

  it('puts the filter and the cursor in the query, and an id only in the path', () => {
    const { service, http, base } = setup();
    service.claims({ status: 'CONFIRMED', cursor: 'abc' }).subscribe();
    const list = http.expectOne((r) => r.url === `${base}/api/lost-and-found/reception/claims`);
    expect(list.request.params.get('status')).toBe('CONFIRMED');
    expect(list.request.params.get('cursor')).toBe('abc');
    list.flush({ items: [], nextCursor: null });

    service.history('4c7e2a90-5b13-4d68-8f0a-1e9d3b6c7a25').subscribe();
    http.expectOne(`${base}/api/lost-and-found/reception/items/4c7e2a90-5b13-4d68-8f0a-1e9d3b6c7a25/history`).flush({ itemId: 'x', events: [] });
    http.verify();
  });

  it('sends the reason and the code in the body, trimmed, never in the address', () => {
    const { service, http, base } = setup();
    service.reject('c1', '  El color no coincide.  ').subscribe();
    const reject = http.expectOne(`${base}/api/lost-and-found/reception/claims/c1/reject`);
    expect(reject.request.body).toEqual({ reason: 'El color no coincide.' });
    reject.flush({});

    service.deliver('6BTH4WNC').subscribe();
    const delivery = http.expectOne(`${base}/api/lost-and-found/reception/deliveries`);
    expect(delivery.request.url).not.toContain('6BTH4WNC');
    expect(delivery.request.body).toEqual({ code: '6BTH4WNC' });
    delivery.flush({});
    http.verify();
  });

  it('answers a wrong, an expired and a used code with one 403 the screen cannot tell apart', () => {
    const { service, http, base } = setup();
    const problems: unknown[] = [];
    for (let i = 0; i < 3; i++) {
      service.deliver('AAAAAAAA').subscribe({ error: (e: AppHttpError) => problems.push(deskProblem(e.apiError)) });
      http.expectOne(`${base}/api/lost-and-found/reception/deliveries`).flush(body(403, 'El código no es válido.'), { status: 403, statusText: 'Forbidden' });
    }
    expect(problems).toEqual([{ kind: 'forbidden' }, { kind: 'forbidden' }, { kind: 'forbidden' }]);
  });

  it('reads the wait from a 429 on a delivery', () => {
    const { service, http, base } = setup();
    let problem: unknown;
    service.deliver('AAAAAAAA').subscribe({ error: (e: AppHttpError) => (problem = deskProblem(e.apiError)) });
    http
      .expectOne(`${base}/api/lost-and-found/reception/deliveries`)
      .flush(body(429, 'Demasiados intentos.'), { status: 429, statusText: 'Too Many Requests', headers: new HttpHeaders({ 'Retry-After': '540' }) });
    expect(problem).toEqual({ kind: 'throttled', seconds: 540 });
  });

  it('reads a 409 on a decision as a conflict, whatever its three causes were', () => {
    const { service, http, base } = setup();
    let problem: unknown;
    service.confirm('c1').subscribe({ error: (e: AppHttpError) => (problem = deskProblem(e.apiError)) });
    http.expectOne(`${base}/api/lost-and-found/reception/claims/c1/confirm`).flush(body(409, 'Esta acción no es posible en el estado actual.'), { status: 409, statusText: 'Conflict' });
    expect(problem).toEqual({ kind: 'conflict' });
  });
});
