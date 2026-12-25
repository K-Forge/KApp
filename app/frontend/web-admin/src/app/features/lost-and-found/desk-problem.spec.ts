import { describe, expect, it } from 'vitest';
import type { ApiError } from '../../core/http/api-error.model';
import { deskMessage, deskProblem, waitText } from './desk-problem';

const error = (status: number, extra: Partial<ApiError> = {}): ApiError => ({
  timestamp: 't',
  status,
  error: 'x',
  message: 'm',
  path: '/api/lost-and-found/reception/claims',
  ...extra,
});

describe('deskProblem', () => {
  it('says "not available" only when nothing is there to answer: 502, 504 and a 503 with no Retry-After', () => {
    expect(deskProblem(error(502)).kind).toBe('unavailable');
    expect(deskProblem(error(504)).kind).toBe('unavailable');
    expect(deskProblem(error(503, { message: 'This part of KApp is not available right now. Try again in a moment.' })).kind).toBe('unavailable');
  });

  it('tells the service being busy from it being off: a 503 with Retry-After is busy and nothing was spent', () => {
    expect(deskProblem(error(503, { retryAfterSeconds: 1 }))).toEqual({ kind: 'busy', seconds: 1 });
  });

  it('still tells them apart when the browser cannot read the header, by the gateway\'s own words', () => {
    expect(deskProblem(error(503, { message: 'Estamos atendiendo muchas solicitudes. Vuelve a intentarlo en un momento.' }))).toEqual({
      kind: 'busy',
      seconds: null,
    });
  });

  it('keeps a failure of the service and the person\'s own connection apart from "not available"', () => {
    expect(deskProblem(error(500)).kind).toBe('failed');
    expect(deskProblem(error(0)).kind).toBe('offline');
  });

  it('carries the 429 wait, and none when it could not be read', () => {
    expect(deskProblem(error(429, { retryAfterSeconds: 540 }))).toEqual({ kind: 'throttled', seconds: 540 });
    expect(deskProblem(error(429))).toEqual({ kind: 'throttled', seconds: null });
  });

  it('does not guess which of the cases a 409 or a 403 was', () => {
    expect(deskProblem(error(409, { message: 'Esta acción no es posible en el estado actual.' }))).toEqual({ kind: 'conflict' });
    expect(deskProblem(error(403))).toEqual({ kind: 'forbidden' });
  });
});

describe('deskMessage', () => {
  it('never offers to retry a locked desk before the wait is over', () => {
    const text = deskMessage({ kind: 'throttled', seconds: 540 });
    expect(text).toContain('9 min');
    expect(text.toLowerCase()).not.toContain('try again now');
  });

  it('gives the wrong, expired and used code one message, naming none of them', () => {
    const text = deskMessage({ kind: 'forbidden' }, 'delivery');
    expect(text).not.toMatch(/expired|used|wrong/i);
  });

  it('says in words that the service is not available, and not that there are no objects', () => {
    const text = deskMessage({ kind: 'unavailable' }, 'read');
    expect(text).toContain('not an empty list');
    expect(text).not.toMatch(/no objects|nothing found/i);
  });

  it('writes the wait as minutes and seconds', () => {
    expect(waitText(45)).toBe('45 s');
    expect(waitText(60)).toBe('1 min');
    expect(waitText(200)).toBe('3 min 20 s');
  });
});
