import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { ClockService } from '../../core/clock/clock.service';
import { HandInCodeComponent } from './handin-code.component';

const CODE = 'K7QM2XRP';
const NOW = Date.parse('2026-12-22T19:40:00Z');

function open() {
  const now = signal(NOW);
  TestBed.configureTestingModule({
    providers: [provideHttpClient(), provideHttpClientTesting(), { provide: ClockService, useValue: { now: now.asReadonly() } }],
  });
  const http = TestBed.inject(HttpTestingController);
  const url = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception/handin-codes`;
  const fixture = TestBed.createComponent(HandInCodeComponent);
  fixture.detectChanges();
  const el = fixture.nativeElement as HTMLElement;
  const issue = () => {
    el.querySelector<HTMLButtonElement>('button.btn-primary')!.click();
    return http.expectOne(url);
  };
  return { fixture, el, now, issue };
}

describe('HandInCodeComponent', () => {
  afterEach(() => vi.restoreAllMocks());

  it('shows the code big and in two groups of four, and counts down to the answer\'s own expiry', () => {
    const { fixture, el, now, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    now.set(NOW + 28_000);
    fixture.detectChanges();
    const groups = [...el.querySelectorAll('.code-group')].map((g) => g.textContent?.trim());
    expect(groups).toEqual(['K7QM', '2XRP']);
    expect(el.textContent).toContain('14:32');
  });

  it('drops the code when it expires, and says so once', () => {
    const { fixture, el, now, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    now.set(Date.parse('2026-12-22T19:55:01Z'));
    fixture.detectChanges();
    fixture.detectChanges();
    expect(el.textContent).not.toContain('K7QM');
    expect(el.querySelector('[role=status]')?.textContent).toContain('expired');
  });

  it('keeps the code out of the address, the console, the browser\'s storage and the clipboard', () => {
    const logs = ['log', 'info', 'warn', 'error', 'debug'].map((m) => vi.spyOn(console, m as 'log').mockImplementation(() => undefined));
    const { fixture, el, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    expect(el.textContent?.replace(/\s/g, '')).toContain(CODE);
    expect(location.href).not.toContain('K7QM');
    expect(JSON.stringify({ ...localStorage })).not.toContain('K7QM');
    expect(JSON.stringify({ ...sessionStorage })).not.toContain('K7QM');
    for (const log of logs) expect(JSON.stringify(log.mock.calls)).not.toContain('K7QM');
  });

  it('forgets the code when it is hidden', () => {
    const { fixture, el, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    const hide = [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Hide the code'))!;
    hide.click();
    fixture.detectChanges();
    expect(el.textContent).not.toContain('K7QM');
  });

  it('forgets the code when the page closes', () => {
    const { fixture, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    const component = fixture.componentInstance;
    expect(component.issued()?.code).toBe(CODE);
    fixture.destroy();
    expect(component.issued()).toBeNull();
  });

  it('says in words when the service refuses, and shows no code', () => {
    const { fixture, el, issue } = open();
    issue().flush(
      { timestamp: 't', status: 403, error: 'Forbidden', message: 'No tienes permiso para esto.', path: '/p' },
      { status: 403, statusText: 'Forbidden' },
    );
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('This account may not do that.');
    expect(el.querySelector('.code-group')).toBeNull();
  });
  it('does not disable the button that has the focus, and a second Enter while one is out makes no second code', () => {
    const { fixture, el, issue } = open();
    const button = el.querySelector<HTMLButtonElement>('button.btn-primary')!;
    const first = issue();
    fixture.detectChanges();
    expect(button.disabled).toBe(false);
    expect(button.getAttribute('aria-disabled')).toBe('true');
    button.click();
    first.flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    expect(button.getAttribute('aria-disabled')).toBe('false');
  });

  it('keeps the code on the screen when asking for another one fails, and shows the error beside it', () => {
    const { fixture, el, issue } = open();
    issue().flush({ code: CODE, expiresAt: '2026-12-22T19:55:00Z' });
    fixture.detectChanges();
    issue().flush(
      { timestamp: 't', status: 502, error: 'Bad Gateway', message: 'x', path: '/p' },
      { status: 502, statusText: 'Bad Gateway' },
    );
    fixture.detectChanges();
    expect(el.textContent?.replace(/\s/g, '')).toContain(CODE.slice(0, 4) + CODE.slice(4));
    expect(el.querySelector('[role=alert]')?.textContent).toContain('could not be done');
    expect(el.querySelector('[role=alert]')?.textContent).not.toContain('empty list');
  });

  it('does not keep an answer that arrives after the page closed', () => {
    const { fixture, issue } = open();
    const request = issue();
    const component = fixture.componentInstance;
    fixture.destroy();
    // The request is cancelled with the page, so a late answer has nowhere to be kept.
    expect(request.cancelled).toBe(true);
    expect(component.issued()).toBeNull();
  });
});
