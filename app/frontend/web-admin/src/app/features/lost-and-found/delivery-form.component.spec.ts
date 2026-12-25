import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ClockService } from '../../core/clock/clock.service';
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

function open(lockedUntil: number | null = null, lockKnown = true) {
  const now = signal(NOW);
  TestBed.configureTestingModule({ providers: [{ provide: ClockService, useValue: { now: now.asReadonly() } }] });
  const fixture = TestBed.createComponent(DeliveryFormComponent);
  fixture.componentRef.setInput('claim', CLAIM);
  fixture.componentRef.setInput('lockedUntil', lockedUntil);
  fixture.componentRef.setInput('lockKnown', lockKnown);
  const sent = vi.fn();
  const cancelled = vi.fn();
  fixture.componentInstance.send.subscribe(sent);
  fixture.componentInstance.cancelled.subscribe(cancelled);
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
  const submit = () => {
    el.querySelector('form')!.dispatchEvent(new Event('submit'));
    fixture.detectChanges();
  };
  const live = () => [...el.querySelectorAll('[role=alert],[role=status]')].map((n) => `${n.getAttribute('role')}:${n.textContent}`);
  return { fixture, el, now, sent, cancelled, toCode, type, submit, live };
}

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
    const { el, sent, toCode, type, submit } = open();
    toCode();
    type('6bth 4wn-c');
    expect(el.querySelector('input')!.value).toBe(CODE);
    type('6BTH4W0C');
    submit();
    expect(sent).not.toHaveBeenCalled();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('That is not a code');
  });

  it('hands the code up once, empties the field at once, and keeps it out of everything else', () => {
    const logs = ['log', 'info', 'warn', 'error', 'debug'].map((m) => vi.spyOn(console, m as 'log').mockImplementation(() => undefined));
    const { fixture, el, sent, toCode, type, submit } = open();
    toCode();
    type(CODE);
    submit();
    expect(sent).toHaveBeenCalledExactlyOnceWith(CODE);
    expect(el.querySelector('input')!.value).toBe('');
    fixture.detectChanges();
    expect(JSON.stringify({ ...localStorage, ...sessionStorage })).not.toContain(CODE);
    expect(location.href).not.toContain(CODE);
    expect(el.textContent).not.toContain(CODE);
    for (const log of logs) expect(JSON.stringify(log.mock.calls)).not.toContain(CODE);
  });

  it('sends nothing while a request is out, and does not close under it', () => {
    const { fixture, el, sent, cancelled, toCode, type, submit } = open();
    toCode();
    fixture.componentRef.setInput('busy', true);
    fixture.detectChanges();
    type(CODE);
    submit();
    expect(sent).not.toHaveBeenCalled();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Cancel'))!.click();
    expect(cancelled).not.toHaveBeenCalled();
    fixture.componentRef.setInput('busy', false);
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Cancel'))!.click();
    expect(cancelled).toHaveBeenCalledOnce();
  });

  it('shows what the panel says about the last attempt', () => {
    const { fixture, el, toCode } = open();
    toCode();
    fixture.componentRef.setInput('error', 'The code is not valid');
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('The code is not valid');
    expect(el.querySelector('input')?.getAttribute('aria-invalid')).toBe('true');
  });

  it('while locked, counts down to the time the server gave and sends nothing even for a right code', () => {
    const { fixture, el, sent, now, toCode, type, submit } = open(NOW + 540_000);
    toCode();
    expect(el.textContent).toContain('9 min');
    now.set(NOW + 300_000);
    fixture.detectChanges();
    expect(el.textContent).toContain('4 min');
    type(CODE);
    submit();
    expect(sent).not.toHaveBeenCalled();
    expect(el.querySelector('button[type=submit]')?.getAttribute('aria-disabled')).toBe('true');
  });

  it('keeps the time left out of every live region: only the start and the end are announced', () => {
    const { fixture, el, now, toCode, live } = open(NOW + 540_000);
    toCode();
    const before = live();
    expect(before.join('|')).not.toContain('min');
    expect(before.some((t) => t.startsWith('status:') && t.includes('locked'))).toBe(true);
    for (const seconds of [1, 2, 61, 301]) {
      now.set(NOW + seconds * 1000);
      fixture.detectChanges();
      expect(live()).toEqual(before);
    }
    expect(el.textContent).toContain('3 min');
  });

  it('opens again when the lock ends, and says so once', () => {
    const { fixture, el, now, toCode } = open(NOW + 60_000);
    toCode();
    now.set(NOW + 61_000);
    fixture.detectChanges();
    expect(el.querySelector('[role=status]')?.textContent).toContain('open again');
    expect(el.querySelector('button[type=submit]')?.getAttribute('aria-disabled')).toBe('false');
  });

  it('when the time was not known, does not say the desk is open again at the end of the guess: it says to try, and that it may still be locked', () => {
    const { fixture, el, now, toCode } = open(NOW + 60_000, false);
    toCode();
    expect(el.textContent).not.toMatch(/\d+ min/);
    now.set(NOW + 61_000);
    fixture.detectChanges();
    const text = el.textContent ?? '';
    expect(text).not.toContain('The desk is open again');
    expect(text).toContain('We do not know if the desk is open again');
    expect(text).toContain('You can try again');
    expect(el.querySelector('[role=status]')?.textContent).toContain('You can try again');
  });
});
