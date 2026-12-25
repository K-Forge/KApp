import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { describe, expect, it } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { LostAndFoundPage } from './lost-and-found.page';

function open() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([])] });
  const http = TestBed.inject(HttpTestingController);
  const url = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/categories`;
  const fixture = TestBed.createComponent(LostAndFoundPage);
  fixture.detectChanges();
  const url2 = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception/items`;
  const answer = (status: number, body: object, statusText = '') => {
    http.expectOne(url).flush(body, { status, statusText });
    fixture.detectChanges();
    return (fixture.nativeElement as HTMLElement).textContent ?? '';
  };
  return { fixture, answer, http, itemsUrl: url2 };
}

const gateway = (status: number, message: string) => ({ timestamp: 't', status, error: 'e', message, path: '/api/lost-and-found/categories' });

describe('LostAndFoundPage', () => {
  it('says in words that lost and found is not available when the service is off, and shows no list', () => {
    const { answer, fixture } = open();
    const text = answer(503, gateway(503, 'This part of KApp is not available right now. Try again in a moment.'), 'Service Unavailable');
    expect(text).toContain('not available yet');
    expect(text).toContain('not an empty list');
    expect(fixture.nativeElement.querySelector('table, ul, li')).toBeNull();
    expect(fixture.nativeElement.querySelector('[role="alert"]')).not.toBeNull();
  });

  it('keeps a failure of the service apart from "not available", and offers to check again', () => {
    const { answer, fixture } = open();
    const text = answer(500, gateway(500, 'boom'), 'Internal Server Error');
    expect(text).toContain('We could not read lost and found');
    expect(text).not.toContain('not available yet');
    expect(fixture.nativeElement.querySelector('button')?.textContent).toContain('Check again');
  });

  it('says the connection is the problem when the request never arrives', () => {
    const { answer } = open();
    expect(answer(0, new ProgressEvent('error'))).toContain('No connection');
  });

  it('does not offer to check again for an account the server refuses, and does not say why', () => {
    const { answer, fixture } = open();
    const text = answer(403, gateway(403, 'No tienes permiso para esto.'), 'Forbidden');
    expect(text).toContain('This account may not open lost and found');
    expect(fixture.nativeElement.querySelector('button')).toBeNull();
  });

  it('opens the desk once the service answers: the code button, with the focus, and the objects', async () => {
    const { answer, fixture, http, itemsUrl } = open();
    answer(200, { items: [{ code: 'KEYS', name: 'Llaves', photoAllowed: true }] });
    http.expectOne((r) => r.url === itemsUrl).flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    await fixture.whenStable();
    const button = (fixture.nativeElement as HTMLElement).querySelector('button.btn-primary');
    expect(button?.textContent).toContain('Generate a code');
    expect(document.activeElement).toBe(button);
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('There are no objects with this filter.');
  });
});
