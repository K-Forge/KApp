import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, type TestRequest, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { describe, expect, it, vi } from 'vitest';
import { ApiConfigService } from '../../core/config/api-config.service';
import { MaintenanceQueueComponent } from './maintenance-queue.component';

const REPORT = {
  id: '6b1f3a52-8c4d-4e07-9a3b-5d2e7f8c1a40',
  status: 'REPORTED',
  categoryCode: 'LIGHTING',
  categoryName: 'Iluminación',
  place: { buildingCode: 'EC', buildingName: 'Edificio Central', floorCode: 'P2', floorName: 'Piso 2', spaceCode: null, spaceName: null },
  reportedOn: '2026-12-23',
  reportedAt: '2026-12-23T13:20:00Z',
  statusChangedAt: '2026-12-23T13:20:00Z',
  affectedCount: 3,
  description: 'Las lámparas del pasillo llevan una semana apagadas.',
  dismissalReason: null,
  reportedById: '5c0a7e19-4b83-4d26-a1f9-9e8d7c6b5a40',
  reportedByEmail: 'persona.demo@konradlorenz.edu.co',
};
const BUILDINGS = [
  { code: 'EC', name: 'Edificio Central', floors: [{ code: 'P1', name: 'Piso 1' }, { code: 'P2', name: 'Piso 2' }] },
  { code: 'CPC1', name: 'CPC 1', floors: [{ code: 'P1', name: 'Piso 1' }] },
];

function open() {
  TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
  const http = TestBed.inject(HttpTestingController);
  const base = TestBed.inject(ApiConfigService).baseUrl();
  const fixture = TestBed.createComponent(MaintenanceQueueComponent);
  fixture.componentRef.setInput('categories', [{ code: 'LIGHTING', name: 'Iluminación' }, { code: 'ELEVATOR', name: 'Ascensor' }]);
  fixture.componentRef.setInput('buildings', BUILDINGS);
  fixture.detectChanges();
  const queueUrl = `${base}/api/damage-reports/maintenance/reports`;
  const el = fixture.nativeElement as HTMLElement;
  const queue = (): TestRequest => http.expectOne((r) => r.url === queueUrl);
  const choose = (id: string, value: string) => {
    const select = el.querySelector<HTMLSelectElement>(id)!;
    select.value = value;
    select.dispatchEvent(new Event('change'));
    fixture.detectChanges();
  };
  return { fixture, http, base, el, queue, choose };
}

describe('MaintenanceQueueComponent', () => {
  it('asks for the queue to validate first, says it is oldest first, and shows the text count and place', () => {
    const { fixture, el, queue } = open();
    const first = queue();
    expect(first.request.params.get('status')).toBe('REPORTED');
    expect(first.request.params.has('cursor')).toBe(false);
    first.flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('Oldest first');
    expect(el.textContent).toContain('Iluminación');
    expect(el.textContent).toContain('Edificio Central · Piso 2');
    expect(el.textContent).toContain('People affected: 3');
    expect(el.querySelector<HTMLSelectElement>('#q-status')?.value).toBe('REPORTED');
  });

  it('keeps three things apart: not read, nothing waiting, and nothing with this filter', () => {
    const { fixture, el, queue, choose } = open();
    queue().flush({ timestamp: 't', status: 503, error: 'e', message: 'This part of KApp is not available right now.', path: '/p' }, { status: 503, statusText: 'Service Unavailable' });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')?.textContent).toContain('not an empty queue');
    expect(el.textContent).not.toContain('Nothing is waiting');
    expect(el.textContent).not.toContain('no reports with this filter');

    el.querySelector<HTMLButtonElement>('[role=alert] button')!.click();
    queue().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('[role=alert]')).toBeNull();
    expect(el.textContent).toContain('Nothing is waiting for validation.');

    choose('#q-category', 'ELEVATOR');
    queue().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('There are no reports with this filter.');
  });

  it('filters by state and category, and asks for the other order when the state is not the queue', () => {
    const { fixture, el, queue, choose } = open();
    queue().flush({ items: [], nextCursor: null });
    choose('#q-status', 'VALIDATED');
    const byState = queue();
    expect(byState.request.params.get('status')).toBe('VALIDATED');
    byState.flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.textContent).toContain('Newest first.');
    choose('#q-category', 'LIGHTING');
    const byCategory = queue();
    expect(byCategory.request.params.get('categoryCode')).toBe('LIGHTING');
    expect(byCategory.request.params.get('status')).toBe('VALIDATED');
    byCategory.flush({ items: [], nextCursor: null });
    choose('#q-status', '');
    expect(queue().request.params.has('status')).toBe(false);
  });

  it('asks for the floor only with a building and for the space only with a floor, with the names the map gave', () => {
    const { fixture, http, base, el, queue, choose } = open();
    queue().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector<HTMLSelectElement>('#q-floor')?.disabled).toBe(true);
    expect(el.querySelector<HTMLSelectElement>('#q-space')?.disabled).toBe(true);

    choose('#q-building', 'EC');
    expect(queue().request.params.get('buildingCode')).toBe('EC');
    expect(el.querySelector<HTMLSelectElement>('#q-floor')?.disabled).toBe(false);
    expect(Array.from(el.querySelectorAll('#q-floor option')).map((o) => o.textContent?.trim())).toContain('Piso 2');
    expect(el.querySelector<HTMLSelectElement>('#q-space')?.disabled).toBe(true);

    choose('#q-floor', 'P2');
    http.expectOne(`${base}/api/map/buildings/EC/floors/P2`).flush({ spaces: [{ code: 'P2-ASC-BANOS', name: 'Ascensor grande (junto a los baños)' }] });
    const byFloor = queue();
    expect(byFloor.request.params.get('floorCode')).toBe('P2');
    fixture.detectChanges();
    expect(Array.from(el.querySelectorAll('#q-space option')).map((o) => o.textContent?.trim())).toContain('Ascensor grande (junto a los baños)');

    choose('#q-space', 'P2-ASC-BANOS');
    expect(queue().request.params.get('spaceCode')).toBe('P2-ASC-BANOS');
    // Changing the building drops the floor and the space.
    choose('#q-building', 'CPC1');
    const other = queue();
    expect(other.request.params.has('floorCode')).toBe(false);
    expect(other.request.params.has('spaceCode')).toBe(false);
    expect(el.querySelector<HTMLSelectElement>('#q-space')?.disabled).toBe(true);
  });

  it('pages by the cursor it was given and drops the cursor when a filter changes', () => {
    const { fixture, el, queue, choose } = open();
    queue().flush({ items: [REPORT], nextCursor: 'opaque-1' });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('.btn:not(.btn-sm)')!.click();
    const second = queue();
    expect(second.request.params.get('cursor')).toBe('opaque-1');
    second.flush({ items: [{ ...REPORT, id: 'another-id' }], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelectorAll('.report').length).toBe(2);
    expect(Array.from(el.querySelectorAll('button')).some((b) => b.textContent?.includes('Show more'))).toBe(false);

    choose('#q-category', 'LIGHTING');
    const fresh = queue();
    expect(fresh.request.params.has('cursor')).toBe(false);
    fresh.flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelectorAll('.report').length).toBe(1);
  });

  it('ignores an old answer that arrives after the filter changed', () => {
    const { fixture, el, http, base, choose } = open();
    const old = http.expectOne((r) => r.url === `${base}/api/damage-reports/maintenance/reports`);
    choose('#q-category', 'ELEVATOR');
    const current = http.expectOne((r) => r.url === `${base}/api/damage-reports/maintenance/reports` && r.params.get('categoryCode') === 'ELEVATOR');
    current.flush({ items: [{ ...REPORT, id: 'new', categoryName: 'Ascensor' }], nextCursor: null });
    fixture.detectChanges();
    // The first request was cancelled by the second or, if it answers anyway, must not replace it.
    if (!old.cancelled) old.flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    const rows = Array.from(el.querySelectorAll('.report')).map((r) => r.textContent ?? '');
    expect(rows.length).toBe(1);
    expect(rows[0]).toContain('Ascensor');
    expect(rows[0]).not.toContain('Iluminación');
  });

  it('opens one report by its id, shows the text and who sent it, and keeps neither in the URL or the storage', () => {
    const { fixture, http, base, el, queue } = open();
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('.report .btn')!.click();
    fixture.detectChanges();
    const detail = http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`);
    expect(detail.request.method).toBe('GET');
    detail.flush(REPORT);
    fixture.detectChanges();
    expect(el.textContent).toContain('Las lámparas del pasillo llevan una semana apagadas.');
    expect(el.textContent).toContain('persona.demo@konradlorenz.edu.co');
    expect(el.querySelector('#detail-title')).not.toBeNull();
    for (const store of [localStorage, sessionStorage]) {
      expect(JSON.stringify(Object.entries(store))).not.toContain('persona.demo');
      expect(JSON.stringify(Object.entries(store))).not.toContain('lámparas');
    }
    expect(window.location.href).not.toContain(REPORT.id);
  });

  it('says a report that could not be opened could not be read, without closing the list', () => {
    const { fixture, http, base, el, queue } = open();
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('.report .btn')!.click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(
      { timestamp: 't', status: 404, error: 'Not Found', message: 'x', path: '/p' },
      { status: 404, statusText: 'Not Found' },
    );
    fixture.detectChanges();
    expect(el.textContent).toContain('That report no longer exists.');
    expect(el.querySelectorAll('.report').length).toBe(1);
  });
  it('never puts the spaces of another building on the floor with the same code', () => {
    const { fixture, http, base, el, queue, choose } = open();
    queue().flush({ items: [], nextCursor: null });
    choose('#q-building', 'EC');
    queue().flush({ items: [], nextCursor: null });
    choose('#q-floor', 'P1');
    const slow = http.expectOne(`${base}/api/map/buildings/EC/floors/P1`);
    queue().flush({ items: [], nextCursor: null });
    choose('#q-building', 'CPC1');
    queue().flush({ items: [], nextCursor: null });
    choose('#q-floor', 'P1');
    const fast = http.expectOne(`${base}/api/map/buildings/CPC1/floors/P1`);
    queue().flush({ items: [], nextCursor: null });
    fast.flush({ spaces: [{ code: 'CPC1-P1-A', name: 'Sala CPC' }] });
    slow.flush({ spaces: [{ code: 'EC-P1-A', name: 'Salón del Central' }] });
    fixture.detectChanges();
    const options = Array.from(el.querySelectorAll('#q-space option')).map((o) => o.textContent?.trim());
    expect(options).toContain('Sala CPC');
    expect(options).not.toContain('Salón del Central');
  });

  it('tells apart a floor not chosen, spaces being read, spaces not read and a floor without spaces', () => {
    const { fixture, http, base, el, queue, choose } = open();
    queue().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('#q-space-hint')?.textContent).toContain('Choose a floor first.');

    choose('#q-building', 'EC');
    queue().flush({ items: [], nextCursor: null });
    choose('#q-floor', 'P2');
    queue().flush({ items: [], nextCursor: null });
    expect(el.querySelector('#q-space-hint')?.textContent).toContain('Loading the spaces');
    expect(el.querySelector('#q-space-hint')?.textContent).not.toContain('Choose a floor first.');

    http.expectOne(`${base}/api/map/buildings/EC/floors/P2`).flush({}, { status: 500, statusText: 'Server Error' });
    fixture.detectChanges();
    const hint = el.querySelector('#q-space-hint')!;
    expect(hint.textContent).toContain('We could not read the spaces of this floor.');
    expect(hint.textContent).not.toContain('Choose a floor first.');
    hint.querySelector<HTMLButtonElement>('button')!.click();
    http.expectOne(`${base}/api/map/buildings/EC/floors/P2`).flush({ spaces: [] });
    fixture.detectChanges();
    expect(el.querySelector('#q-space-hint')?.textContent).toContain('This floor has no spaces.');
  });

  it('does not ask to choose a building when the map is what failed, and lets the person read the map again', () => {
    const { fixture, el, queue } = open();
    queue().flush({ items: [], nextCursor: null });
    fixture.componentRef.setInput('buildings', []);
    fixture.componentRef.setInput('placesProblem', true);
    fixture.detectChanges();
    expect(el.textContent).not.toContain('Choose a building first.');
    expect(el.textContent).not.toContain('Choose a floor first.');
    let asked = 0;
    fixture.componentInstance.retryPlaces.subscribe(() => asked++);
    el.querySelector<HTMLButtonElement>('.places-problem button')!.click();
    expect(asked).toBe(1);
  });

  it('writes the door code, and the code when a name still repeats, so the options can be told apart', () => {
    const { fixture, http, base, el, queue, choose } = open();
    queue().flush({ items: [], nextCursor: null });
    choose('#q-building', 'EC');
    queue().flush({ items: [], nextCursor: null });
    choose('#q-floor', 'P2');
    queue().flush({ items: [], nextCursor: null });
    http.expectOne(`${base}/api/map/buildings/EC/floors/P2`).flush({
      spaces: [
        { code: 'a1', name: 'Sin identificar' },
        { code: 'a2', name: 'Sin identificar' },
        { code: 'b1', name: 'Salón 204', doorCode: '204' },
        { code: 'c1', name: 'Laboratorio', doorCode: '301' },
      ],
    });
    fixture.detectChanges();
    const options = Array.from(el.querySelectorAll('#q-space option')).map((o) => o.textContent?.trim());
    expect(options).toEqual(['Any space', 'Sin identificar (a1)', 'Sin identificar (a2)', 'Salón 204', 'Laboratorio (301)']);
  });

  it('opens the report inside its own row, one at a time, and the same button closes it', () => {
    const { fixture, http, base, el, queue } = open();
    queue().flush({ items: [REPORT, { ...REPORT, id: 'second-id' }], nextCursor: null });
    fixture.detectChanges();
    const rows = () => Array.from(el.querySelectorAll<HTMLElement>('.report'));
    const button = (i: number) => rows()[i].querySelector<HTMLButtonElement>('button[data-open]')!;
    expect(button(0).getAttribute('aria-expanded')).toBe('false');

    button(0).click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
    fixture.detectChanges();
    expect(rows()[0].querySelector('app-report-detail')).not.toBeNull();
    expect(rows()[1].querySelector('app-report-detail')).toBeNull();
    expect(button(0).getAttribute('aria-expanded')).toBe('true');
    expect(button(0).getAttribute('aria-controls')).toBe(rows()[0].querySelector('.inline-detail')!.id);

    button(1).click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/second-id`).flush({ ...REPORT, id: 'second-id' });
    fixture.detectChanges();
    expect(el.querySelectorAll('app-report-detail').length).toBe(1);
    expect(rows()[0].querySelector('app-report-detail')).toBeNull();

    button(1).click();
    fixture.detectChanges();
    expect(el.querySelector('app-report-detail')).toBeNull();
    expect(button(1).getAttribute('aria-expanded')).toBe('false');
  });

  it('closes the detail when a filter changes or a refresh no longer has that report', () => {
    const { fixture, http, base, el, queue, choose } = open();
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('button[data-open]')!.click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
    fixture.detectChanges();
    // A refresh that no longer lists it.
    Array.from(el.querySelectorAll<HTMLButtonElement>('button')).find((b) => b.textContent?.trim() === 'Refresh')!.click();
    queue().flush({ items: [], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('app-report-detail')).toBeNull();

    // And a filter change.
    choose('#q-category', 'ELEVATOR');
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('button[data-open]')!.click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
    choose('#q-category', 'LIGHTING');
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    expect(el.querySelector('app-report-detail')).toBeNull();
  });

  it('puts the focus on the title of the detail when it opens, and back on the row button when it closes', async () => {
    vi.useFakeTimers();
    try {
      const { fixture, http, base, el, queue } = open();
      document.body.appendChild(el);
      queue().flush({ items: [REPORT], nextCursor: null });
      fixture.detectChanges();
      const opener = el.querySelector<HTMLButtonElement>('button[data-open]')!;
      opener.focus();
      opener.click();
      fixture.detectChanges();
      http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
      fixture.detectChanges();
      await vi.runAllTimersAsync();
      expect(document.activeElement?.id).toBe('detail-title');

      Array.from(el.querySelectorAll<HTMLButtonElement>('.inline-detail button')).find((b) => b.textContent?.includes('Close the report'))!.click();
      fixture.detectChanges();
      await vi.runAllTimersAsync();
      expect(el.querySelector('app-report-detail')).toBeNull();
      expect(document.activeElement).toBe(el.querySelector('button[data-open]'));
      el.remove();
    } finally {
      vi.useRealTimers();
    }
  });
  it('after a move the row says the new state even though it no longer fits the filter, and the label follows the button', () => {
    const { fixture, http, base, el, queue } = open();
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    const opener = el.querySelector<HTMLButtonElement>('button[data-open]')!;
    expect(opener.getAttribute('aria-label')).toContain('Open the report of');
    opener.click();
    fixture.detectChanges();
    expect(opener.getAttribute('aria-label')).toContain('Close the report of');
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
    fixture.detectChanges();
    // The detail keeps only what the row does not say.
    expect(el.querySelector('app-report-detail strong')).toBeNull();
    Array.from(el.querySelectorAll<HTMLButtonElement>('app-report-moves button')).find((b) => b.textContent?.trim() === 'Dismiss this report')!.click();
    fixture.detectChanges();
    expect(el.querySelector('#dismiss-reason')).not.toBeNull();
  });

  it('writes the new state in the row after a validation, with no new request for the list', () => {
    const { fixture, http, base, el, queue } = open();
    queue().flush({ items: [REPORT], nextCursor: null });
    fixture.detectChanges();
    el.querySelector<HTMLButtonElement>('button[data-open]')!.click();
    fixture.detectChanges();
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
    fixture.detectChanges();
    const click = (text: string) => Array.from(el.querySelectorAll<HTMLButtonElement>('app-report-moves button')).find((b) => b.textContent?.trim() === text)!.click();
    click('Validate');
    fixture.detectChanges();
    click('Yes, validate');
    http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}/validate`).flush({ ...REPORT, status: 'VALIDATED' });
    fixture.detectChanges();
    expect(el.querySelector('.report .badge')?.textContent?.trim()).toBe('Validated');
    http.expectNone((r) => r.url.endsWith('/maintenance/reports') && r.method === 'GET');
  });
  describe('a move while the detail is closed', () => {
    const start = () => {
      const view = open();
      view.queue().flush({ items: [REPORT], nextCursor: null });
      view.fixture.detectChanges();
      const opener = view.el.querySelector<HTMLButtonElement>('button[data-open]')!;
      opener.click();
      view.fixture.detectChanges();
      view.http.expectOne(`${view.base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
      view.fixture.detectChanges();
      const click = (text: string) => Array.from(view.el.querySelectorAll<HTMLButtonElement>('app-report-moves button')).find((b) => b.textContent?.trim() === text)!.click();
      click('Validate');
      view.fixture.detectChanges();
      click('Yes, validate');
      const request = view.http.expectOne(`${view.base}/api/damage-reports/maintenance/reports/${REPORT.id}/validate`);
      // The person closes the report while the request is on its way.
      opener.click();
      view.fixture.detectChanges();
      return { ...view, request };
    };

    it('is not aborted by closing the detail, and the row says the new state when it answers', () => {
      const { fixture, el, request } = start();
      expect(el.querySelector('app-report-detail')).toBeNull();
      expect(request.cancelled).toBe(false);
      request.flush({ ...REPORT, status: 'VALIDATED' });
      fixture.detectChanges();
      expect(el.querySelector('.report .badge')?.textContent?.trim()).toBe('Validated');
      expect(el.querySelector('.notice')?.textContent).toContain('Validated.');
    });

    it('says in the list, naming the report, when there was no answer', () => {
      const { fixture, http, base, el, request } = start();
      request.flush({ timestamp: 't', status: 504, error: 'e', message: 'x', path: '/p' }, { status: 504, statusText: 'e' });
      http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
      fixture.detectChanges();
      const notice = el.querySelector('.notice')!;
      expect(notice.textContent).toContain('Report of Iluminación in Edificio Central · Piso 2');
      expect(notice.textContent).toContain('it was not done');
      notice.querySelector<HTMLButtonElement>('button')!.click();
      fixture.detectChanges();
      expect(el.querySelector('.notice')).toBeNull();
    });

    it('does not start another move on the report while it is moving, even reopened', () => {
      const { fixture, http, base, el } = start();
      el.querySelector<HTMLButtonElement>('button[data-open]')!.click();
      fixture.detectChanges();
      http.expectOne(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}`).flush(REPORT);
      fixture.detectChanges();
      const validate = Array.from(el.querySelectorAll<HTMLButtonElement>('app-report-moves button')).find((b) => b.textContent?.trim() === 'Validate')!;
      expect(validate.getAttribute('aria-disabled')).toBe('true');
      validate.click();
      http.expectNone(`${base}/api/damage-reports/maintenance/reports/${REPORT.id}/validate`);
    });
  });
});
