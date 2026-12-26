import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { MaintenancePage } from './maintenance.page';

function open() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = TestBed.inject(ApiConfigService).baseUrl();
  const fixture = TestBed.createComponent(MaintenancePage);
  fixture.detectChanges();
  const answer = (status: number, body: object, statusText = '') => {
    http.expectOne(`${base}/api/damage-reports/categories`).flush(body, { status, statusText });
    fixture.detectChanges();
    return (fixture.nativeElement as HTMLElement).textContent ?? '';
  };
  return { fixture, answer, http, base, el: fixture.nativeElement as HTMLElement };
}

const gateway = (status: number, message: string) => ({ timestamp: 't', status, error: 'e', message, path: '/api/damage-reports/categories' });

describe('MaintenancePage', () => {
  it('says in words that the service is not available when it is off, and shows no queue', () => {
    const { answer, el } = open();
    const text = answer(503, gateway(503, 'This part of KApp is not available right now. Try again in a moment.'), 'Service Unavailable');
    expect(text).toContain('Damage reports are not available yet');
    expect(text).toContain('not an empty queue');
    expect(el.querySelector('ul, li, select')).toBeNull();
    expect(el.querySelector('[role="alert"]')).not.toBeNull();
  });

  it('keeps a failure apart from "not available", and offers to check again', () => {
    const { answer, el } = open();
    const text = answer(500, gateway(500, 'boom'), 'Internal Server Error');
    expect(text).toContain('We could not read the damage reports');
    expect(text).not.toContain('not available yet');
    expect(el.querySelector('button')?.textContent).toContain('Check again');
  });

  it('says the connection is the problem when the request never arrives', () => {
    const { answer } = open();
    expect(answer(0, new ProgressEvent('error'))).toContain('No connection');
  });

  it('does not offer to check again for an account the server refuses', () => {
    const { answer, el } = open();
    const text = answer(403, gateway(403, 'No tienes permiso para esto.'), 'Forbidden');
    expect(text).toContain('This account may not open the damage reports');
    expect(el.querySelector('button')).toBeNull();
  });

  it('opens on the queue to validate once the service answers', () => {
    const { answer, http, base, fixture, el } = open();
    answer(200, { items: [{ code: 'LIGHTING', name: 'Iluminación' }] });
    http.expectOne((r) => r.url === `${base}/api/map/buildings`).flush([]);
    const queue = http.expectOne((r) => r.url === `${base}/api/damage-reports/maintenance/reports`);
    expect(queue.request.params.get('status')).toBe('REPORTED');
    queue.flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('Nothing is waiting for validation.');
    expect(el.textContent).toContain('Oldest first');
  });

  it('keeps showing the reports when the map cannot name the places, and says the place filters are off', () => {
    const { answer, http, base, fixture, el } = open();
    answer(200, { items: [] });
    http.expectOne((r) => r.url === `${base}/api/map/buildings`).flush(gateway(503, 'x'), { status: 503, statusText: 'Service Unavailable' });
    http.expectOne((r) => r.url === `${base}/api/damage-reports/maintenance/reports`).flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('place filters are off');
    expect(el.querySelector<HTMLSelectElement>('#q-building')?.disabled).toBe(true);
  });
});
