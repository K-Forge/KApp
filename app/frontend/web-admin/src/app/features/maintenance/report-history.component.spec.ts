import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { actorText, eventLabel } from './maintenance-format';
import type { MaintenanceReport } from './maintenance.model';
import { ReportHistoryComponent } from './report-history.component';

const ME = '2b6d9e41-5c08-4a73-8f1e-7d3a0c4b9e62';
const AUTHOR = '5c0a7e19-4b83-4d26-a1f9-9e8d7c6b5a40';
const OTHER = '9f8e7d6c-5b4a-4392-8170-6f5e4d3c2b1a';
const REPORT = {
  id: 'c93e5d17-2a68-4b4f-8e01-7f6a9d3b2c85',
  status: 'VALIDATED',
  statusChangedAt: '2026-12-22T15:05:31Z',
  reportedById: AUTHOR,
} as MaintenanceReport;
const EVENTS = [
  { id: 'e1', type: 'REPORTED', at: '2026-12-22T13:20:00Z', actorId: AUTHOR, fromStatus: null, toStatus: 'REPORTED', reason: null },
  { id: 'e2', type: 'VALIDATED', at: '2026-12-22T15:05:31Z', actorId: ME, fromStatus: 'REPORTED', toStatus: 'VALIDATED', reason: null },
  { id: 'e3', type: 'REOPENED', at: '2026-12-23T10:00:00Z', actorId: OTHER, fromStatus: 'VALIDATED', toStatus: 'IN_REVIEW', reason: null },
  { id: 'e4', type: 'DISMISSED', at: '2026-12-24T10:00:00Z', actorId: OTHER, fromStatus: 'IN_REVIEW', toStatus: 'DISMISSED', reason: 'El texto nombra a una persona.' },
];

function open() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = TestBed.inject(ApiConfigService).baseUrl();
  const fixture = TestBed.createComponent(ReportHistoryComponent);
  fixture.componentRef.setInput('report', REPORT);
  fixture.componentRef.setInput('ownId', ME);
  fixture.detectChanges();
  const el = fixture.nativeElement as HTMLElement;
  const url = `${base}/api/damage-reports/maintenance/reports/${REPORT.id}/history`;
  const toggle = () => el.querySelector<HTMLButtonElement>('.toggle')!;
  return { fixture, http, el, url, toggle };
}

describe('who did it', () => {
  it('says you, whoever sent the report, or another person from maintenance, and never the id', () => {
    expect(actorText(ME, ME, AUTHOR)).toBe('You');
    expect(actorText(AUTHOR, ME, AUTHOR)).toBe('Whoever sent the report');
    expect(actorText(OTHER, ME, AUTHOR)).toBe('Another person from maintenance');
    expect(actorText(OTHER, null, AUTHOR)).toBe('Another person from maintenance');
  });

  it('shows an event type it does not know as it came', () => {
    expect(eventLabel('REOPENED')).toBe('REOPENED');
    expect(eventLabel('WITHDRAWN')).toBe('Withdrawn by its author');
  });
});

describe('ReportHistoryComponent', () => {
  it('reads nothing until it is opened, then says it is loading, and reads once', () => {
    const { fixture, http, el, url, toggle } = open();
    http.expectNone(url);
    expect(toggle().getAttribute('aria-expanded')).toBe('false');
    expect(el.querySelector('.history')).toBeNull();
    toggle().click();
    fixture.detectChanges();
    expect(toggle().getAttribute('aria-expanded')).toBe('true');
    expect(el.querySelector('.history')?.textContent).toContain('Loading');
    http.expectOne(url).flush({ reportId: REPORT.id, events: EVENTS });
    fixture.detectChanges();
    http.expectNone(url);
  });

  it('lists the events oldest first as they come, with from and to, the reason, and who without ids', () => {
    const { fixture, http, el, url, toggle } = open();
    toggle().click();
    http.expectOne(url).flush({ reportId: REPORT.id, events: EVENTS });
    fixture.detectChanges();
    const items = Array.from(el.querySelectorAll('li')).map((li) => li.textContent ?? '');
    expect(items.length).toBe(4);
    expect(items[0]).toContain('Reported');
    expect(items[0]).toContain('Whoever sent the report');
    expect(items[0]).toContain('Now Waiting for validation');
    expect(items[1]).toContain('Validated by maintenance');
    expect(items[1]).toContain('You');
    expect(items[1]).toContain('From Waiting for validation to Validated');
    expect(items[2]).toContain('REOPENED');
    expect(items[2]).toContain('Another person from maintenance');
    expect(items[2]).toContain('From Validated to IN_REVIEW');
    expect(items[3]).toContain('Reason: El texto nombra a una persona.');
    for (const id of [ME, AUTHOR, OTHER]) expect(el.textContent).not.toContain(id);
  });

  it('tells apart empty and could not be read, and reads again on Try again', () => {
    const { fixture, http, el, url, toggle } = open();
    toggle().click();
    http.expectOne(url).flush({ timestamp: 't', status: 500, error: 'e', message: 'x', path: '/p' }, { status: 500, statusText: 'e' });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')).not.toBeNull();
    expect(el.textContent).not.toContain('no history yet');
    el.querySelector<HTMLButtonElement>('[role=alert] button')!.click();
    http.expectOne(url).flush({ reportId: REPORT.id, events: [] });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')).toBeNull();
    expect(el.textContent).toContain('This report has no history yet.');
  });

  it('reads an open history again after a move, and does not read a closed one', () => {
    const { fixture, http, el, url, toggle } = open();
    // Closed: a move reads nothing.
    fixture.componentRef.setInput('report', { ...REPORT, status: 'IN_PROGRESS', statusChangedAt: '2026-12-23T00:00:00Z' });
    fixture.detectChanges();
    http.expectNone(url);
    toggle().click();
    http.expectOne(url).flush({ reportId: REPORT.id, events: EVENTS.slice(0, 2) });
    fixture.detectChanges();
    fixture.componentRef.setInput('report', { ...REPORT, status: 'RESOLVED', statusChangedAt: '2026-12-24T00:00:00Z' });
    fixture.detectChanges();
    // What was read stays while it is read again.
    expect(el.querySelectorAll('li').length).toBe(2);
    http.expectOne(url).flush({ reportId: REPORT.id, events: EVENTS });
    fixture.detectChanges();
    expect(el.querySelectorAll('li').length).toBe(4);
  });

  it('keeps nothing of an answer that arrives after it was closed', () => {
    const { fixture, http, el, url, toggle } = open();
    toggle().click();
    const request = http.expectOne(url);
    toggle().click();
    fixture.detectChanges();
    request.flush({ reportId: REPORT.id, events: EVENTS });
    fixture.detectChanges();
    expect(el.querySelector('.history')).toBeNull();
  });
});
