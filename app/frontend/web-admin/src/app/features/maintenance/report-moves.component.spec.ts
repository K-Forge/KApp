import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { ReportMovesComponent } from './report-moves.component';
import { ReportMovesService } from './report-moves.service';
import type { MaintenanceReport } from './maintenance.model';
import { movesFor, offeredMoves, reasonProblem, tidyReason } from './maintenance-format';

const REPORT: MaintenanceReport = {
  id: '6b1f3a52-8c4d-4e07-9a3b-5d2e7f8c1a40',
  status: 'REPORTED',
  categoryCode: 'LIGHTING',
  categoryName: 'Iluminación',
  place: { buildingCode: 'EC', buildingName: 'Edificio Central' },
  reportedOn: '2026-12-23',
  reportedAt: '2026-12-23T13:20:00Z',
  statusChangedAt: '2026-12-23T13:20:00Z',
  affectedCount: 3,
  description: 'Las lámparas del pasillo llevan una semana apagadas.',
  dismissalReason: null,
  reportedById: '5c0a7e19-4b83-4d26-a1f9-9e8d7c6b5a40',
  reportedByEmail: 'persona.demo@konradlorenz.edu.co',
};
const ERR = (status: number, message = 'x') => [{ timestamp: 't', status, error: 'e', message, path: '/p' }, { status, statusText: 'e' }] as const;

function open(report: MaintenanceReport = REPORT, own = false) {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = TestBed.inject(ApiConfigService).baseUrl();
  const fixture = TestBed.createComponent(ReportMovesComponent);
  fixture.componentRef.setInput('report', report);
  fixture.componentRef.setInput('own', own);
  const changes: MaintenanceReport[] = [];
  TestBed.inject(ReportMovesService).changes.subscribe((r) => changes.push(r));
  fixture.detectChanges();
  const el = fixture.nativeElement as HTMLElement;
  const url = (move: string) => `${base}/api/damage-reports/maintenance/reports/${report.id}/${move}`;
  const get = () => `${base}/api/damage-reports/maintenance/reports/${report.id}`;
  const button = (text: string) => Array.from(el.querySelectorAll<HTMLButtonElement>('button')).find((b) => b.textContent?.trim() === text)!;
  const labels = () => Array.from(el.querySelectorAll('.actions button')).map((b) => b.textContent?.trim());
  return { fixture, http, el, url, get, button, labels, changes };
}

afterEach(() => vi.useRealTimers());

describe('what each state offers', () => {
  it('follows the contract, and offers nothing in a final or unknown state', () => {
    expect(movesFor('REPORTED')).toEqual(['validate', 'dismiss']);
    expect(movesFor('VALIDATED')).toEqual(['start', 'resolve', 'dismiss']);
    expect(movesFor('IN_PROGRESS')).toEqual(['resolve', 'dismiss']);
    for (const state of ['RESOLVED', 'DISMISSED', 'WITHDRAWN', 'SOMETHING_NEW', '']) expect(movesFor(state)).toEqual([]);
  });

  it('takes validate and dismiss away from the author of the report', () => {
    expect(offeredMoves('REPORTED', true)).toEqual([]);
    expect(offeredMoves('VALIDATED', true)).toEqual(['start', 'resolve']);
  });

  it('counts a reason the way the server does', () => {
    expect(tidyReason('  una\r\ndos\ttres\n ')).toBe('una dos tres');
    expect(reasonProblem('         corto ')).toBe('short');
    expect(reasonProblem('x'.repeat(10))).toBeNull();
    expect(reasonProblem('x'.repeat(300))).toBeNull();
    expect(reasonProblem('x'.repeat(301))).toBe('long');
    expect(reasonProblem(`${'x'.repeat(9)}\n\n\n`)).toBe('short');
  });
});

describe('ReportMovesComponent', () => {
  it('offers Validate and Dismiss for a new report, with the warning next to the button, and nothing for a final one', () => {
    const { el, labels, fixture } = open();
    expect(labels()).toEqual(['Validate', 'Dismiss this report']);
    expect(el.textContent).toContain('Validating makes the text visible to the whole community');
    fixture.componentRef.setInput('report', { ...REPORT, status: 'RESOLVED' });
    fixture.detectChanges();
    expect(labels()).toEqual([]);
    expect(el.textContent).toContain('nothing left to do');
  });

  it('explains why an own report cannot be validated or dismissed', () => {
    const { el, labels } = open(REPORT, true);
    expect(labels()).toEqual([]);
    expect(el.textContent).toContain('You sent this report, so you cannot validate or dismiss it');
  });

  it('asks before validating, says the text will be public, and sends one request even with two clicks', () => {
    const { el, http, url, button, fixture, changes } = open();
    button('Validate').click();
    fixture.detectChanges();
    http.expectNone(url('validate'));
    expect(el.textContent).toContain('Validate this report? It cannot be undone.');
    expect(el.textContent).toContain('visible to the whole community');
    const yes = button('Yes, validate');
    yes.click();
    yes.click();
    const req = http.expectOne(url('validate'));
    expect(req.request.method).toBe('POST');
    req.flush({ ...REPORT, status: 'VALIDATED' });
    fixture.detectChanges();
    expect(changes.map((r) => r.status)).toEqual(['VALIDATED']);
    expect(el.querySelector('#move-result')?.textContent).toContain('Validated.');
  });

  it('starts the work without asking', () => {
    const { http, url, button, fixture, changes } = open({ ...REPORT, status: 'VALIDATED' });
    button('Start the work').click();
    http.expectOne(url('start')).flush({ ...REPORT, status: 'IN_PROGRESS' });
    fixture.detectChanges();
    expect(changes[0].status).toBe('IN_PROGRESS');
  });

  it('asks before resolving, also straight from VALIDATED', () => {
    const { http, url, button, fixture, el } = open({ ...REPORT, status: 'VALIDATED' });
    button('Mark as resolved').click();
    fixture.detectChanges();
    http.expectNone(url('resolve'));
    expect(el.textContent).toContain('Mark this report as resolved?');
    button('Yes, it is resolved').click();
    http.expectOne(url('resolve')).flush({ ...REPORT, status: 'RESOLVED' });
  });

  it('asks for a reason of 10 to 300 characters before sending, and sends it only in the body', () => {
    const { el, http, url, button, fixture, changes } = open();
    button('Dismiss this report').click();
    fixture.detectChanges();
    const box = el.querySelector<HTMLTextAreaElement>('#dismiss-reason')!;
    expect(el.textContent).toContain('reads this');
    box.value = 'corto';
    box.dispatchEvent(new Event('input'));
    button('Dismiss the report').click();
    fixture.detectChanges();
    http.expectNone(url('dismiss'));
    expect(el.querySelector('#dismiss-error')?.textContent).toContain('at least 10');

    box.value = 'El texto nombra a una persona.\nVuelva a enviarlo sin el nombre.';
    box.dispatchEvent(new Event('input'));
    button('Dismiss the report').click();
    const req = http.expectOne(url('dismiss'));
    expect(req.request.body).toEqual({ reason: 'El texto nombra a una persona. Vuelva a enviarlo sin el nombre.' });
    expect(req.request.url).not.toContain('nombra');
    req.flush({ ...REPORT, status: 'DISMISSED', dismissalReason: 'x' });
    fixture.detectChanges();
    expect(changes[0].status).toBe('DISMISSED');
    for (const store of [localStorage, sessionStorage]) expect(JSON.stringify(Object.entries(store))).not.toContain('nombra');
  });

  it('keeps what was written when the dismissal is refused, and says nothing was done', () => {
    const { el, http, url, button, fixture, changes } = open();
    button('Dismiss this report').click();
    fixture.detectChanges();
    const box = el.querySelector<HTMLTextAreaElement>('#dismiss-reason')!;
    box.value = 'Un motivo que se debe conservar.';
    box.dispatchEvent(new Event('input'));
    button('Dismiss the report').click();
    http.expectOne(url('dismiss')).flush(...ERR(503, 'busy'));
    fixture.detectChanges();
    expect(el.querySelector<HTMLTextAreaElement>('#dismiss-reason')?.value).toBe('Un motivo que se debe conservar.');
    expect(el.textContent).toContain('nothing was done');
    expect(changes).toEqual([]);
  });

  it('on a 409 reads the report again, says where it stands, and repeats nothing', () => {
    const { el, http, url, get, button, fixture, changes } = open();
    button('Validate').click();
    fixture.detectChanges();
    button('Yes, validate').click();
    http.expectOne(url('validate')).flush(...ERR(409));
    http.expectOne(get()).flush({ ...REPORT, status: 'DISMISSED' });
    fixture.detectChanges();
    http.expectNone(url('validate'));
    expect(changes.map((r) => r.status)).toEqual(['DISMISSED']);
    expect(el.querySelector('#move-result')?.textContent).toContain('It is now: Dismissed');
    expect(el.querySelector('#move-result')?.textContent).toContain('Nothing was repeated');
  });

  for (const status of [0, 500, 502, 504]) {
    it(`with no answer (${status}) reads again and says it was not done when the state is the same`, () => {
      const { el, http, url, get, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
      button('Start the work').click();
      http.expectOne(url('start')).flush(...ERR(status));
      http.expectOne(get()).flush({ ...REPORT, status: 'VALIDATED' });
      fixture.detectChanges();
      expect(el.querySelector('#move-result')?.textContent).toContain('it was not done');
      http.expectNone(url('start'));
    });
  }

  it('with no answer and a state that moved, says what the read showed without saying who did it', () => {
    const { el, http, url, get, button, fixture, changes } = open({ ...REPORT, status: 'VALIDATED' });
    button('Start the work').click();
    http.expectOne(url('start')).flush(...ERR(504));
    http.expectOne(get()).flush({ ...REPORT, status: 'IN_PROGRESS' });
    fixture.detectChanges();
    expect(changes[0].status).toBe('IN_PROGRESS');
    expect(el.querySelector('#move-result')?.textContent).toContain('it is now In progress');
  });

  it('with no answer and no way to read again, says it does not know', () => {
    const { el, http, url, get, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
    button('Start the work').click();
    http.expectOne(url('start')).flush(...ERR(500));
    http.expectOne(get()).flush(...ERR(500));
    fixture.detectChanges();
    expect(el.querySelector('#move-result')?.textContent).toContain('we do not know if it was done');
  });

  it('a 503 with Retry-After says nothing was done and does not read again', () => {
    const { el, http, url, get, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
    button('Start the work').click();
    http.expectOne(url('start')).flush(...ERR(503, 'busy'), );
    fixture.detectChanges();
    http.expectNone(get());
    expect(el.querySelector('#move-result')?.textContent).toContain('nothing was done');
  });

  it('puts the focus on the result after a move', async () => {
    vi.useFakeTimers();
    const { el, http, url, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
    document.body.appendChild(el);
    button('Start the work').click();
    http.expectOne(url('start')).flush({ ...REPORT, status: 'IN_PROGRESS' });
    fixture.detectChanges();
    await vi.runAllTimersAsync();
    expect(document.activeElement?.id).toBe('move-result');
    el.remove();
  });
  describe('the reason of a dismissal when there was no answer', () => {
    const write = (el: HTMLElement, text: string) => {
      const box = el.querySelector<HTMLTextAreaElement>('#dismiss-reason')!;
      box.value = text;
      box.dispatchEvent(new Event('input'));
    };
    const attempt = () => {
      const view = open();
      view.button('Dismiss this report').click();
      view.fixture.detectChanges();
      write(view.el, 'Un motivo largo que se debe conservar.');
      view.button('Dismiss the report').click();
      return view;
    };

    it('keeps the form and what was typed when the report is still as it was', () => {
      const { el, http, url, get, fixture } = attempt();
      http.expectOne(url('dismiss')).flush(...ERR(504));
      http.expectOne(get()).flush(REPORT);
      fixture.detectChanges();
      expect(el.querySelector<HTMLTextAreaElement>('#dismiss-reason')?.value).toBe('Un motivo largo que se debe conservar.');
      expect(el.querySelector('form')?.textContent).toContain('it was not done');
    });

    it('keeps it when the report could not be read again either', () => {
      const { el, http, url, get, fixture } = attempt();
      http.expectOne(url('dismiss')).flush(...ERR(502));
      http.expectOne(get()).flush(...ERR(500));
      fixture.detectChanges();
      expect(el.querySelector<HTMLTextAreaElement>('#dismiss-reason')?.value).toBe('Un motivo largo que se debe conservar.');
      expect(el.querySelector('form')?.textContent).toContain('we do not know if it was done');
    });

    it('closes it and forgets the reason when the report reached a final state', () => {
      const { el, http, url, get, fixture } = attempt();
      http.expectOne(url('dismiss')).flush(...ERR(0));
      http.expectOne(get()).flush({ ...REPORT, status: 'DISMISSED' });
      fixture.detectChanges();
      expect(el.querySelector('#dismiss-reason')).toBeNull();
      expect(el.querySelector('#move-result')?.textContent).toContain('it is now Dismissed');
    });

    it('on a 409 keeps it while dismissing is still possible, and closes it when it is not', () => {
      const first = attempt();
      first.http.expectOne(first.url('dismiss')).flush(...ERR(409));
      first.http.expectOne(first.get()).flush({ ...REPORT, status: 'VALIDATED' });
      first.fixture.detectChanges();
      expect(first.el.querySelector<HTMLTextAreaElement>('#dismiss-reason')?.value).toBe('Un motivo largo que se debe conservar.');
      TestBed.resetTestingModule();
      const second = attempt();
      second.http.expectOne(second.url('dismiss')).flush(...ERR(409));
      second.http.expectOne(second.get()).flush({ ...REPORT, status: 'RESOLVED' });
      second.fixture.detectChanges();
      expect(second.el.querySelector('#dismiss-reason')).toBeNull();
    });
  });

  it('knows a report is moving after its detail was closed and opened again, and starts no second move', () => {
    const { http, url, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
    button('Start the work').click();
    http.expectOne(url('start'));
    fixture.destroy();
    const again = TestBed.createComponent(ReportMovesComponent);
    again.componentRef.setInput('report', { ...REPORT, status: 'VALIDATED' });
    again.detectChanges();
    const start = Array.from((again.nativeElement as HTMLElement).querySelectorAll('button')).find((b) => b.textContent?.trim() === 'Start the work')!;
    expect(start.getAttribute('aria-disabled')).toBe('true');
    start.click();
    http.expectNone(url('start'));
  });
  for (const answer of [200, 504]) {
    it(`shows the result of a move that was sent, then closed and opened again before the answer (${answer})`, () => {
      const { http, url, get, button, fixture } = open({ ...REPORT, status: 'VALIDATED' });
      button('Start the work').click();
      const request = http.expectOne(url('start'));
      fixture.destroy();
      const again = TestBed.createComponent(ReportMovesComponent);
      again.componentRef.setInput('report', { ...REPORT, status: 'VALIDATED' });
      again.detectChanges();
      const el = again.nativeElement as HTMLElement;
      if (answer === 200) {
        request.flush({ ...REPORT, status: 'IN_PROGRESS' });
      } else {
        request.flush(...ERR(504));
        http.expectOne(get()).flush({ ...REPORT, status: 'VALIDATED' });
      }
      again.detectChanges();
      const text = el.querySelector('#move-result')?.textContent ?? '';
      expect(text).toContain(answer === 200 ? 'The work started.' : 'it was not done');
      // Said once, and read: the list has nothing left to repeat.
      expect(TestBed.inject(ReportMovesService).notice(REPORT.id)).toBeNull();
    });
  }
});
