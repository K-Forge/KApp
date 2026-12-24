import { TestBed, type ComponentFixture } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting, type TestRequest } from '@angular/common/http/testing';
import { provideRouter } from '@angular/router';
import type { Building } from '../buildings/building.model';
import type { SpaceType } from '../spaces/space.model';
import { fingerprint, fromDetail, updateSpace } from './floor-draft';
import { loadDraft, storeDraft } from './floor-draft.store';
import { FloorEditorPage } from './floor-editor.page';
import type { FloorDetail, FloorLayoutRequest, VerticalCore } from './floor.model';

const BUILDING: Building = {
  id: 'b-b',
  code: 'B',
  name: 'Bloque B',
  campus: 'Sede Principal',
  aliases: [],
  wings: [],
  floors: [{ code: 'P1', level: 1, name: 'Piso 1', width: 320, height: 160, status: 'DRAFT', accessibility: 'STEP_FREE' }],
};

const TYPES: SpaceType[] = [
  { code: 'CLASSROOM', name: 'Aula', category: 'TEACHING' },
  { code: 'STAIRS', name: 'Escalera', category: 'CIRCULATION' },
  { code: 'OTHER', name: 'Sin identificar', category: 'OTHER' },
];

function detail(version: number, names: string[] = ['101']): FloorDetail {
  return {
    code: 'P1',
    level: 1,
    name: 'Piso 1',
    status: 'DRAFT',
    accessibility: 'STEP_FREE',
    width: 320,
    height: 160,
    version,
    buildingId: 'b-b',
    buildingCode: 'B',
    buildingName: 'Bloque B',
    campus: 'Sede Principal',
    corridors: [],
    spaces: names.map((code, i) => ({
      id: `s-${code}`,
      code,
      doorCode: code,
      name: `Aula ${code}`,
      typeCode: 'CLASSROOM',
      buildingId: 'b-b',
      buildingCode: 'B',
      campus: 'Sede Principal',
      floorCode: 'P1',
      floorLevel: 1,
      aliases: [],
      shape: [
        { x: i * 40, y: 0 },
        { x: i * 40 + 40, y: 0 },
        { x: i * 40 + 40, y: 40 },
        { x: i * 40, y: 40 },
      ],
      doors: [{ from: { x: i * 40 + 10, y: 40 }, to: { x: i * 40 + 30, y: 40 } }],
      effectiveAccessibility: 'STEP_FREE',
    })),
  };
}

/** Node's own localStorage needs a file to work; the device draft needs a real one here. */
function memoryStorage(): Storage {
  const items = new Map<string, string>();
  return {
    get length() {
      return items.size;
    },
    clear: () => items.clear(),
    getItem: (key) => items.get(key) ?? null,
    key: (index) => [...items.keys()][index] ?? null,
    removeItem: (key) => void items.delete(key),
    setItem: (key, value) => void items.set(key, String(value)),
  };
}

describe('FloorEditorPage', () => {
  let fixture: ComponentFixture<FloorEditorPage>;
  let page: FloorEditorPage;
  let http: HttpTestingController;

  beforeEach(async () => {
    vi.stubGlobal('localStorage', memoryStorage());
    await TestBed.configureTestingModule({
      imports: [FloorEditorPage],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([])],
    }).compileComponents();
    fixture = TestBed.createComponent(FloorEditorPage);
    page = fixture.componentInstance;
    http = TestBed.inject(HttpTestingController);
    fixture.componentRef.setInput('building', 'B');
    fixture.componentRef.setInput('floor', 'P1');
  });

  afterEach(() => vi.unstubAllGlobals());

  function open(floor: FloorDetail, cores: VerticalCore[] = []): void {
    fixture.detectChanges();
    http.expectOne((r) => r.url.endsWith('/api/map/buildings/B')).flush({ ...BUILDING, wings: [{ code: 'N', name: 'Norte' }] });
    http.expectOne((r) => r.url.endsWith('/api/map/buildings/B/floors/P1')).flush(floor);
    http.expectOne((r) => r.url.endsWith('/api/map/space-types')).flush(TYPES);
    http.expectOne((r) => r.url.endsWith('/api/map/spaces/search')).flush({ content: [], page: 0, size: 100, totalElements: 0, totalPages: 0 });
    http.expectOne((r) => r.url.endsWith('/api/map/buildings/B/vertical-cores')).flush(cores);
    fixture.detectChanges();
  }

  function expectSave(): TestRequest {
    return http.expectOne((r) => r.method === 'PUT' && r.url.endsWith('/api/map/buildings/B/floors/P1/layout'));
  }

  it('offers back the changes this device kept, instead of dropping or applying them silently', () => {
    const server = detail(1);
    storeDraft('B', 'P1', 1, updateSpace(fromDetail(server), 'c:101', { name: 'Biblioteca' }), fingerprint(fromDetail(server)));

    open(server);

    expect(page.pendingDraft()).not.toBeNull();
    expect(page.pendingOutdated()).toBe(false);
    expect(page.dirty()).toBe(false);

    page.restorePending();
    fixture.detectChanges();

    expect(page.dirty()).toBe(true);
    expect(page.draft()?.spaces[0].name).toBe('Biblioteca');
  });

  it('says so when the kept changes were made on an older drawing, even at the same version', () => {
    const older = detail(1);
    storeDraft('B', 'P1', 1, updateSpace(fromDetail(older), 'c:101', { name: 'Biblioteca' }), fingerprint(fromDetail(older)));
    // Redrawn from the survey since: same version, another drawing.
    const redrawn: FloorDetail = { ...older, width: older.width + 40 };

    open(redrawn);

    expect(page.pendingDraft()).not.toBeNull();
    expect(page.pendingOutdated()).toBe(true);
  });

  it('keeps every change on the device as it is made', () => {
    open(detail(1));

    page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
    fixture.detectChanges();

    expect(loadDraft('B', 'P1')?.draft.spaces.map((s) => s.code)).toEqual(['101', '102']);
  });

  it('calls a stale version a conflict, and keeps the changes that were not saved', () => {
    open(detail(1));
    page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
    fixture.detectChanges();

    page.save();
    expectSave().flush(
      {
        timestamp: '2026-09-23T15:00:00Z',
        status: 409,
        error: 'Conflict',
        message: 'Floor P1 of building B was saved by somebody else',
        path: '/api/map/buildings/B/floors/P1/layout',
        details: [{ field: 'version', issue: 'sent 1, the floor is at 2' }],
      },
      { status: 409, statusText: 'Conflict' },
    );
    fixture.detectChanges();

    expect(page.conflict()).toBe(true);
    expect(page.saveError()).toBeNull();
    expect(page.dirty()).toBe(true);
    expect(loadDraft('B', 'P1')).not.toBeNull();
  });

  describe('a stair tied to the others', () => {
    function withStair(version: number): FloorDetail {
      const base = detail(version);
      return {
        ...base,
        spaces: [
          ...base.spaces,
          {
            ...base.spaces[0], id: 's-esc', code: 'P1-ESC', doorCode: null, name: 'Escalera principal', typeCode: 'STAIRS',
            shape: undefined, doors: [], verticalCode: 'B-ESC-PRINCIPAL',
          },
        ],
      };
    }

    it('keeps its code through a save that only touched another room', () => {
      open(withStair(2));
      page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
      fixture.detectChanges();

      page.save();
      const request = expectSave();
      const sent = (request.request.body as FloorLayoutRequest).spaces;
      request.flush(withStair(3));

      expect(sent.find((s) => s.code === 'P1-ESC')?.verticalCode).toBe('B-ESC-PRINCIPAL');
      expect(sent.find((s) => s.code === '102')?.verticalCode ?? null).toBeNull();
    });

    it('is joined from the inspector, with the codes the building already has offered, and untied by emptying it', () => {
      open(withStair(2), [
        { verticalCode: 'B-ESC-NORTE', typeCode: 'STAIRS', floors: [{ floorCode: 'P2', floorLevel: 2, spaceCode: 'P2-ESC', name: 'Norte' }] },
        { verticalCode: 'B-ESC-PRINCIPAL', typeCode: 'STAIRS', floors: [
          { floorCode: 'P1', floorLevel: 1, spaceCode: 'P1-ESC', name: 'Principal' },
          { floorCode: 'P2', floorLevel: 2, spaceCode: 'P2-ESC', name: 'Principal' },
        ] },
      ]);
      expect(page.verticalOptions()).toEqual([
        { code: 'B-ESC-NORTE', floors: ['P2'] },
        { code: 'B-ESC-PRINCIPAL', floors: ['P2'] },
      ]);

      page.tab.set('space');
      page.selectedKey.set('c:P1-ESC');
      fixture.detectChanges();
      const input = fixture.nativeElement.querySelector('#i-vertical') as HTMLInputElement;
      expect(input.value).toBe('B-ESC-PRINCIPAL');
      expect([...fixture.nativeElement.querySelectorAll('#i-vertical-codes option')].map((o: HTMLOptionElement) => o.value))
        .toEqual(['B-ESC-NORTE', 'B-ESC-PRINCIPAL']);

      input.value = '';
      input.dispatchEvent(new Event('change'));
      expect(page.draft()?.spaces.find((s) => s.code === 'P1-ESC')?.verticalCode).toBeNull();

      input.value = ' B-ESC-NORTE ';
      input.dispatchEvent(new Event('change'));
      expect(page.draft()?.spaces.find((s) => s.code === 'P1-ESC')?.verticalCode).toBe('B-ESC-NORTE');
    });

    it('has no such field on a room, and loses the code with the type', () => {
      open(withStair(2));
      page.tab.set('space');
      page.selectedKey.set('c:101');
      fixture.detectChanges();
      expect(fixture.nativeElement.querySelector('#i-vertical')).toBeNull();

      page.selectedKey.set('c:P1-ESC');
      fixture.detectChanges();
      const type = fixture.nativeElement.querySelector('#i-type') as HTMLSelectElement;
      type.value = 'CLASSROOM';
      type.dispatchEvent(new Event('change'));
      fixture.detectChanges();

      expect(page.draft()?.spaces.find((s) => s.code === 'P1-ESC')?.verticalCode).toBeNull();
      expect(fixture.nativeElement.querySelector('#i-vertical')).toBeNull();
    });

    it('says which stair the server refused, in the words of the portal', () => {
      open(withStair(2));
      page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
      fixture.detectChanges();

      page.save();
      expectSave().flush(
        {
          timestamp: '2026-12-24T12:00:00Z', status: 409, error: 'Conflict', message: 'The floor was not saved: 1 problem(s). Nothing was changed.',
          path: '/api/map/buildings/B/floors/P1/layout',
          details: [{ field: 'spaces[1].verticalCode', issue: "'B-ESC-PRINCIPAL' is already another space on this floor" }],
        },
        { status: 409, statusText: 'Conflict' },
      );
      fixture.detectChanges();

      expect(page.conflict()).toBe(false);
      expect(page.saveError()?.details?.[0].field).toBe('Escalera principal · vertical code');
      const banner = fixture.nativeElement.querySelector('.api-error') as HTMLElement;
      expect(banner.textContent).toContain('Escalera principal');
      expect(banner.textContent).toContain('B-ESC-PRINCIPAL');
    });

    it('keeps its code when changes kept before the field existed are restored', () => {
      const server = withStair(2);
      const old = fromDetail(server);
      const kept = {
        ...updateSpace(old, 'c:101', { name: 'Biblioteca' }),
        spaces: updateSpace(old, 'c:101', { name: 'Biblioteca' }).spaces.map(({ verticalCode: _gone, ...rest }) => rest),
      };
      storeDraft('B', 'P1', 2, kept, fingerprint(old));

      open(server);
      page.restorePending();
      fixture.detectChanges();
      page.save();
      const request = expectSave();
      const sent = (request.request.body as FloorLayoutRequest).spaces;
      request.flush(withStair(3));

      expect(sent.find((s) => s.code === 'P1-ESC')?.verticalCode).toBe('B-ESC-PRINCIPAL');
    });
  });

  it('sends the version it loaded, and forgets the device copy once the floor is saved', () => {
    open(detail(4));
    page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
    fixture.detectChanges();

    page.save();
    const request = expectSave();
    const body = request.request.body as FloorLayoutRequest;
    expect(body.version).toBe(4);
    expect(body.spaces.find((s) => s.code === '102')).toMatchObject({ doorCode: '102', shape: null, doors: [] });

    const saved = detail(5, ['101', '102']);
    saved.spaces[1] = { ...saved.spaces[1], shape: null, doors: [] };
    request.flush(saved);
    fixture.detectChanges();

    expect(page.dirty()).toBe(false);
    expect(page.detail()?.version).toBe(5);
    expect(loadDraft('B', 'P1')).toBeNull();
  });

  it('turns a room outlined on the plan into a box to name, and a drag moves it with its doors', () => {
    open(detail(1));

    page.onBoxDrawn([
      { x: 100, y: 60 },
      { x: 180, y: 60 },
      { x: 180, y: 120 },
      { x: 100, y: 120 },
    ]);
    const drawn = page.selected();
    expect(drawn).toMatchObject({ code: 'P1-01', name: 'Sin identificar' });

    page.onMoved('c:101', 20, 10);
    const moved = page.draft()?.spaces.find((s) => s.code === '101');
    expect(moved?.shape?.[0]).toEqual({ x: 20, y: 10 });
    expect(moved?.doors[0]).toEqual({ from: { x: 30, y: 50 }, to: { x: 50, y: 50 } });

    // Onto the new box: refused, and nothing changes.
    page.onMoved('c:101', 100, 60);
    expect(page.draft()?.spaces.find((s) => s.code === '101')?.shape?.[0]).toEqual({ x: 20, y: 10 });
    expect(page.notice()).toContain('would overlap');
  });

  it('names the space a refusal is about, not its position in the request', () => {
    open(detail(1));
    page.addOne({ doorCode: '102', name: 'Aula 102', typeCode: 'CLASSROOM', wing: null });
    fixture.detectChanges();

    page.save();
    expectSave().flush(
      {
        timestamp: '2026-09-23T15:00:00Z',
        status: 400,
        error: 'Bad Request',
        message: 'The floor was not saved: 1 problem(s). Nothing was changed.',
        path: '/api/map/buildings/B/floors/P1/layout',
        details: [{ field: 'spaces[1].doorCode', issue: "door '102' is already on floor P2 of this building" }],
      },
      { status: 400, statusText: 'Bad Request' },
    );

    expect(page.saveError()?.details?.[0].field).toBe('102 · doorCode');
  });

  describe('placing rooms', () => {
    const BOX_SHAPE = [
      { x: 200, y: 40 },
      { x: 280, y: 40 },
      { x: 280, y: 100 },
      { x: 200, y: 100 },
    ];
    const BOX_DOORS = [{ from: { x: 220, y: 100 }, to: { x: 260, y: 100 } }];

    /** 101 is placed, 405 is inventoried with no place, and P1-01 is a drawn space nobody identified. */
    function floorToPlace(version = 3): FloorDetail {
      const floor = detail(version);
      const base = floor.spaces[0];
      floor.spaces.push(
        { ...base, id: 's-405', code: '405', doorCode: '405', name: 'Aula 405', aliases: ['Cuatrocientos cinco'], wing: 'N', shape: null, doors: [] },
        { ...base, id: 's-box', code: 'P1-01', doorCode: null, name: 'Sin identificar', typeCode: 'OTHER', shape: BOX_SHAPE, doors: BOX_DOORS },
      );
      return floor;
    }

    function pickAndTap(roomKey: string, spaceKey: string): void {
      page.startMatching();
      page.pickRoom(roomKey);
      page.onSpaceTap(spaceKey);
      fixture.detectChanges();
    }

    it('gives the room the unidentified space\'s place in one save, keeping what the room was, and sends the version it loaded', () => {
      open(floorToPlace(3));

      pickAndTap('c:405', 'c:P1-01');

      expect(page.unplaced()).toEqual([]);
      expect(page.takeableKeys().size).toBe(0);
      expect(page.dirty()).toBe(true);

      page.save();
      const request = expectSave();
      const body = request.request.body as FloorLayoutRequest;
      expect(body.version).toBe(3);
      // The unidentified space is not in the request, which is what deletes it: one atomic save.
      expect(body.spaces.map((s) => s.code)).toEqual(['101', '405']);
      expect(body.spaces.find((s) => s.code === '405')).toMatchObject({
        doorCode: '405',
        name: 'Aula 405',
        typeCode: 'CLASSROOM',
        wing: 'N',
        aliases: ['Cuatrocientos cinco'],
        shape: BOX_SHAPE,
        doors: BOX_DOORS,
      });

      const saved = floorToPlace(4);
      saved.spaces = saved.spaces.filter((s) => s.code !== 'P1-01').map((s) => (s.code === '405' ? { ...s, shape: BOX_SHAPE, doors: BOX_DOORS } : s));
      request.flush(saved);
      fixture.detectChanges();

      expect(page.dirty()).toBe(false);
      expect(page.detail()?.version).toBe(4);
      expect(page.matching()).toBe(true);
    });

    it('undoes a match: the room goes back to the list and the space back on the plan', () => {
      open(floorToPlace());
      pickAndTap('c:405', 'c:P1-01');
      expect(page.unplaced()).toHaveLength(0);

      page.undo();
      fixture.detectChanges();

      expect(page.unplaced().map((s) => s.code)).toEqual(['405']);
      expect(page.takeableKeys()).toEqual(new Set(['c:P1-01']));
      expect(page.dirty()).toBe(false);
    });

    it('does not take a space somebody named, nor move a room that already has a place', () => {
      open(floorToPlace());
      page.startMatching();

      // Nothing picked yet: a tap only says so.
      page.onSpaceTap('c:P1-01');
      expect(page.dirty()).toBe(false);
      expect(page.notice()).toContain('Pick a room');

      // 101 is named and placed: it cannot be taken, and nothing changes.
      page.pickRoom('c:405');
      page.onSpaceTap('c:101');
      expect(page.draft()?.spaces.find((s) => s.code === '101')?.shape).toEqual(floorToPlace().spaces[0].shape);
      expect(page.dirty()).toBe(false);
      expect(page.placingRoom()).toBe('c:405');
      expect(page.notice()).toContain('nobody has identified');

      // A room with a place is never offered, and tapping its space with another picked does nothing to it.
      pickAndTap('c:405', 'c:P1-01');
      page.pickRoom('c:101');
      page.onSpaceTap('c:405');
      expect(page.draft()?.spaces.find((s) => s.code === '405')?.shape).toEqual(BOX_SHAPE);
    });

    it('keeps the match on the device and calls a stale version a conflict', () => {
      open(floorToPlace(3));
      pickAndTap('c:405', 'c:P1-01');
      expect(loadDraft('B', 'P1')?.draft.spaces.map((s) => s.code)).toEqual(['101', '405']);

      page.save();
      expectSave().flush(
        {
          timestamp: '2026-09-23T15:00:00Z',
          status: 409,
          error: 'Conflict',
          message: 'Floor P1 of building B was saved by someone else since you opened it.',
          path: '/api/map/buildings/B/floors/P1/layout',
          details: [{ field: 'version', issue: 'you sent 3, the floor is at 4' }],
        },
        { status: 409, statusText: 'Conflict' },
      );
      fixture.detectChanges();

      expect(page.conflict()).toBe(true);
      expect(page.dirty()).toBe(true);
      expect(loadDraft('B', 'P1')).not.toBeNull();
    });

    it('lists the rooms left, narrows them by what is typed, and offers nothing when none is left', () => {
      open(floorToPlace());
      page.startMatching();
      fixture.detectChanges();

      const text = () => (fixture.nativeElement as HTMLElement).textContent ?? '';
      expect(text()).toContain('Aula 405');
      expect(text()).toContain('Rooms left to place: 1');

      pickAndTap('c:405', 'c:P1-01');
      expect(text()).toContain('Rooms left to place: 0');
      expect(text()).toContain('Every room of this floor has a place.');
    });
  });
});
