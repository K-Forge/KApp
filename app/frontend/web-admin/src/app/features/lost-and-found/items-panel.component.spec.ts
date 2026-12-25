import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { ItemsPanelComponent } from './items-panel.component';

const ITEM = {
  id: '4c7e2a90-5b13-4d68-8f0a-1e9d3b6c7a25',
  status: 'IN_STORAGE',
  categoryCode: 'KEYS',
  categoryName: 'Llaves',
  description: 'Llavero azul con tres llaves.',
  place: { buildingCode: 'EC', buildingName: 'Edificio Central', floorName: 'Piso 2' },
  foundAt: '2026-12-22T19:35:00Z',
  handedInBy: '3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73',
  handedInByEmail: 'persona.demo@konradlorenz.edu.co',
  handedInAt: '2026-12-22T19:41:07Z',
  pendingClaims: 1,
};

function open() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = `${TestBed.inject(ApiConfigService).baseUrl()}/api/lost-and-found/reception`;
  const fixture = TestBed.createComponent(ItemsPanelComponent);
  fixture.componentRef.setInput('categories', [{ code: 'KEYS', name: 'Llaves', photoAllowed: true }]);
  fixture.detectChanges();
  return { fixture, http, base, el: fixture.nativeElement as HTMLElement };
}

describe('ItemsPanelComponent', () => {
  it('lists the objects with their description, who handed them in and the claims waiting', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('Llavero azul con tres llaves.');
    expect(el.textContent).toContain('persona.demo@konradlorenz.edu.co');
    expect(el.textContent).toContain('Claims waiting: 1');
    expect(el.textContent).toContain('Edificio Central · Piso 2');
  });

  it('never shows an unreadable list as an empty one', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush(
      { timestamp: 't', status: 502, error: 'Bad Gateway', message: 'x', path: '/p' },
      { status: 502, statusText: 'Bad Gateway' },
    );
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('not an empty list');
    expect(el.textContent).not.toContain('There are no objects');
  });

  it('asks for the filter and the next page by the cursor it was given', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: 'opaque-1' });
    fixture.detectChanges();
    const status = el.querySelector<HTMLSelectElement>('#items-status')!;
    status.value = 'RESERVED';
    status.dispatchEvent(new Event('change'));
    const filtered = http.expectOne((r) => r.url === `${base}/items`);
    expect(filtered.request.params.get('status')).toBe('RESERVED');
    expect(filtered.request.params.has('cursor')).toBe(false);
    filtered.flush({ items: [ITEM], nextCursor: 'opaque-2' });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Show more'))!.click();
    const next = http.expectOne((r) => r.url === `${base}/items`);
    expect(next.request.params.get('cursor')).toBe('opaque-2');
    expect(next.request.params.get('status')).toBe('RESERVED');
  });

  it('reads an object\'s history oldest first, naming Reception only where the event says so', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('See the history'))!.click();
    const actor = '2b6d9e41-5c08-4a73-8f1e-7d3a0c4b9e62';
    http.expectOne(`${base}/items/${ITEM.id}/history`).flush({
      itemId: ITEM.id,
      events: [
        { id: 'e1', type: 'HANDED_IN', at: '2026-12-22T19:41:07Z', actorId: actor, claimId: null, reason: null },
        { id: 'e2', type: 'CLAIM_REJECTED', at: '2026-12-23T15:20:09Z', actorId: actor, claimId: 'c1', reason: 'No menciona el muñeco.' },
        { id: 'e3', type: 'CLAIM_CANCELLED', at: '2026-12-23T16:00:00Z', actorId: actor, claimId: 'c1', reason: null },
      ],
    });
    fixture.detectChanges();
    const rows = [...el.querySelectorAll('.history li')].map((li) => li.textContent?.replace(/\s+/g, ' ').trim() ?? '');
    expect(rows[0]).toContain('Handed in to Reception');
    expect(rows[0]).toContain('account 2b6d9e41');
    expect(rows[0]).not.toContain('Reception · account');
    expect(rows[1]).toContain('Reception · account 2b6d9e41');
    expect(rows[1]).toContain('Reason: No menciona el muñeco.');
    expect(rows[2]).not.toContain('Reception · account');
    expect(rows[2]).not.toContain('claimant');
  });
  const failure = { timestamp: 't', status: 502, error: 'Bad Gateway', message: 'x', path: '/p' };

  it('keeps the objects already read, and their open history, when "Show more" fails, and retries with the same cursor', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: 'opaque-1' });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('See the history'))!.click();
    http.expectOne(`${base}/items/${ITEM.id}/history`).flush({ itemId: ITEM.id, events: [{ id: 'e1', type: 'HANDED_IN', at: '2026-12-22T19:41:07Z', actorId: 'a'.repeat(36), claimId: null, reason: null }] });
    fixture.detectChanges();

    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Show more'))!.click();
    http.expectOne((r) => r.url === `${base}/items`).flush(failure, { status: 502, statusText: 'Bad Gateway' });
    fixture.detectChanges();
    expect(el.textContent).toContain('Llavero azul con tres llaves.');
    expect(el.querySelector('.history li')).not.toBeNull();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('not an empty list');

    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Try again'))!.click();
    const again = http.expectOne((r) => r.url === `${base}/items`);
    expect(again.request.params.get('cursor')).toBe('opaque-1');
    again.flush({ items: [{ ...ITEM, id: 'second' }], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelectorAll('.object').length).toBe(2);
  });

  it('refreshes from the first page with the filters it has, keeping the list until the new one arrives', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    const category = el.querySelector<HTMLSelectElement>('#items-category')!;
    category.value = 'KEYS';
    category.dispatchEvent(new Event('change'));
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();

    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('Refresh'))!.click();
    fixture.detectChanges();
    expect(el.querySelectorAll('.object').length).toBe(1);
    const refresh = http.expectOne((r) => r.url === `${base}/items`);
    expect(refresh.request.params.get('categoryCode')).toBe('KEYS');
    expect(refresh.request.params.has('cursor')).toBe(false);
    refresh.flush({ items: [{ ...ITEM, id: 'new' }, ITEM], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelectorAll('.object').length).toBe(2);
  });

  it('gives each history button a name that says which object it is for', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    const label = [...el.querySelectorAll('.object button')][0].getAttribute('aria-label');
    expect(label).toContain('Llaves');
    expect(label).toContain('Llavero azul');
  });
  it('reads the open histories again when the list is refreshed, so none contradicts the new state', () => {
    const { fixture, http, base, el } = open();
    const events = (type: string) => ({ itemId: ITEM.id, events: [{ id: 'e', type, at: '2026-12-22T19:41:07Z', actorId: 'a'.repeat(36), claimId: null, reason: null }] });
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('See the history'))!.click();
    http.expectOne(`${base}/items/${ITEM.id}/history`).flush(events('CLAIM_SUBMITTED'));
    fixture.detectChanges();

    fixture.componentInstance.refresh();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    http.expectOne(`${base}/items/${ITEM.id}/history`).flush(events('CLAIM_CONFIRMED'));
    fixture.detectChanges();
    expect(el.querySelector('.history')?.textContent).toContain('Claim confirmed');
    expect(el.querySelector('.history')?.textContent).not.toContain('Claim sent');
  });

  it('runs a refresh asked for while a read is out right after it, so a decision is never missed', () => {
    const { fixture, http, base } = open();
    const first = http.expectOne((r) => r.url === `${base}/items`);
    fixture.componentInstance.refresh();
    first.flush({ items: [ITEM], nextCursor: null });
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
  });
  it('does not read the history of an object that is no longer in the list, and closes it', () => {
    const { fixture, http, base, el } = open();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [ITEM], nextCursor: null });
    fixture.detectChanges();
    [...el.querySelectorAll('button')].find((b) => b.textContent?.includes('See the history'))!.click();
    http.expectOne(`${base}/items/${ITEM.id}/history`).flush({ itemId: ITEM.id, events: [] });
    fixture.componentInstance.refresh();
    http.expectOne((r) => r.url === `${base}/items`).flush({ items: [{ ...ITEM, id: 'other' }], nextCursor: null });
    http.expectNone(`${base}/items/${ITEM.id}/history`);
    fixture.detectChanges();
    expect(el.querySelector('.history')).toBeNull();
  });
});
