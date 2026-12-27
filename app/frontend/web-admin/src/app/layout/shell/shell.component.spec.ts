import { TestBed } from '@angular/core/testing';
import { signal } from '@angular/core';
import { provideHttpClient } from '@angular/common/http';
import { provideRouter } from '@angular/router';
import { AuthService, type Renewal } from '../../core/auth/auth.service';
import { TokenStore } from '../../core/auth/token.store';
import { ClockService } from '../../core/clock/clock.service';
import { ShellComponent } from './shell.component';

describe('ShellComponent', () => {
  let fixture: ReturnType<typeof TestBed.createComponent<ShellComponent>>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [ShellComponent],
      providers: [provideHttpClient(), provideRouter([])],
    }).compileComponents();
    fixture = TestBed.createComponent(ShellComponent);
    fixture.detectChanges();
  });

  // Without it a keyboard user walks the whole sidebar before reaching the page's own first
  // control, on every page.
  it('puts the skip link first in the tab order', () => {
    const focusable = fixture.nativeElement.querySelectorAll(
      'a[href], button:not([disabled]), input, select, textarea',
    );
    expect(focusable[0].className).toContain('skip-link');
    expect(focusable[0].textContent.trim()).toBe('Skip to content');
  });

  // main carries tabindex="-1" so it can take focus programmatically while staying out of the
  // tab order; without it, focus() on a non-interactive element does nothing.
  it('gives the skip link somewhere focusable to land', () => {
    const main = fixture.nativeElement.querySelector('main#shell-content');
    expect(main).toBeTruthy();
    expect(main.getAttribute('tabindex')).toBe('-1');
  });

  // A bare fragment href went through the router, which resolved it to the empty route and
  // redirected to /my-token. A skip link that changes the page is worse than none.
  it('moves focus without navigating', () => {
    const link = fixture.nativeElement.querySelector('.skip-link') as HTMLAnchorElement;
    const event = new MouseEvent('click', { bubbles: true, cancelable: true });
    link.dispatchEvent(event);
    fixture.detectChanges();

    expect(event.defaultPrevented).toBe(true);
    expect(document.activeElement).toBe(fixture.nativeElement.querySelector('main#shell-content'));
  });

  // The active item was coloured but not announced, so a screen reader could not say which page
  // it was on. routerLinkActive writes aria-current on whichever link matches at runtime - and
  // it only does that because every link carries this binding. Verified live in the browser;
  // this guards the binding from being dropped.
  it('asks the router to mark the active section for assistive technology', () => {
    const links = [...fixture.nativeElement.querySelectorAll('nav a')] as HTMLElement[];
    expect(links.length).toBeGreaterThan(0);
    for (const link of links) {
      expect(link.getAttribute('ariaCurrentWhenActive')).toBe('page');
    }
  });

  // On an iPad the plan wants the sidebar's width. The button puts it away, says so to
  // assistive technology, and brings it back.
  it('puts the sidebar away and brings it back', () => {
    const shell = fixture.nativeElement.querySelector('.shell') as HTMLElement;
    const toggle = fixture.nativeElement.querySelector('.nav-toggle') as HTMLButtonElement;
    expect(shell.classList).not.toContain('nav-hidden');
    expect(toggle.getAttribute('aria-expanded')).toBe('true');

    toggle.click();
    fixture.detectChanges();
    expect(shell.classList).toContain('nav-hidden');
    expect(toggle.getAttribute('aria-expanded')).toBe('false');
    expect(toggle.getAttribute('aria-controls')).toBe('shell-nav');

    toggle.click();
    fixture.detectChanges();
    expect(shell.classList).not.toContain('nav-hidden');
  });

  // On a phone the same button opens a drawer, which picking a section or Escape closes.
  it('opens the menu as a drawer on a phone and closes it with Escape', () => {
    const shell = fixture.componentInstance;
    shell.narrow.set(true);
    fixture.detectChanges();
    const toggle = fixture.nativeElement.querySelector('.nav-toggle') as HTMLButtonElement;
    expect(toggle.getAttribute('aria-expanded')).toBe('false');

    toggle.click();
    fixture.detectChanges();
    expect(fixture.nativeElement.querySelector('.shell').classList).toContain('drawer-open');
    expect(fixture.nativeElement.querySelector('.nav-backdrop')).toBeTruthy();

    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    fixture.detectChanges();
    expect(fixture.nativeElement.querySelector('.shell').classList).not.toContain('drawer-open');
    expect(fixture.nativeElement.querySelector('.nav-backdrop')).toBeNull();
    // The wide screen's choice is its own: opening a drawer never hid the sidebar.
    expect(shell.navHidden()).toBe(false);
  });
});

describe('ShellComponent session', () => {
  const now = Date.now();
  const clock = signal(now);
  const expire = vi.fn();

  beforeEach(async () => {
    expire.mockReset();
    clock.set(now);
    await TestBed.configureTestingModule({
      imports: [ShellComponent],
      providers: [
        provideHttpClient(),
        provideRouter([]),
        { provide: ClockService, useValue: { now: clock.asReadonly() } },
      ],
    }).compileComponents();
    TestBed.inject(TokenStore).set(tokenExpiringAt(now + 60_000));
    vi.spyOn(TestBed.inject(AuthService), 'expire').mockImplementation(expire);
  });

  afterEach(() => TestBed.inject(TokenStore).clear());

  // Waiting for a 401 left everything the token had read on screen until somebody clicked.
  it('signs out the moment the token runs out, not at the next call', () => {
    const fixture = TestBed.createComponent(ShellComponent);
    fixture.detectChanges();
    TestBed.tick();
    expect(expire).not.toHaveBeenCalled();

    clock.set(now + 59_000);
    TestBed.tick();
    expect(expire).not.toHaveBeenCalled();

    clock.set(now + 60_000);
    TestBed.tick();
    expect(expire).toHaveBeenCalledTimes(1);
  });
});

describe('ShellComponent renewal', () => {
  const now = Date.now();
  const clock = signal(now);
  const expire = vi.fn();
  const renew = vi.fn<() => Promise<Renewal>>();

  beforeEach(async () => {
    expire.mockReset();
    renew.mockReset().mockResolvedValue('renewed');
    clock.set(now);
    await TestBed.configureTestingModule({
      imports: [ShellComponent],
      providers: [
        provideHttpClient(),
        provideRouter([]),
        { provide: ClockService, useValue: { now: clock.asReadonly() } },
      ],
    }).compileComponents();
    TestBed.inject(TokenStore).start({ accessToken: tokenExpiringAt(now + 120_000), refreshToken: 'rt_1' });
    const auth = TestBed.inject(AuthService);
    vi.spyOn(auth, 'expire').mockImplementation(expire);
    vi.spyOn(auth, 'renew').mockImplementation(renew);
    TestBed.createComponent(ShellComponent).detectChanges();
  });

  afterEach(() => TestBed.inject(TokenStore).clear());

  // `exp` is in whole seconds, so the times keep a second away from the edge.
  it('renews the session a minute before the access token runs out, once', () => {
    clock.set(now + 58_000);
    TestBed.tick();
    expect(renew).not.toHaveBeenCalled();

    clock.set(now + 61_000);
    TestBed.tick();
    clock.set(now + 62_000);
    TestBed.tick();
    expect(renew).toHaveBeenCalledTimes(1);
    expect(expire).not.toHaveBeenCalled();
  });

  it('signs out when the token runs out and the session cannot be renewed', async () => {
    renew.mockResolvedValue('ended');

    clock.set(now + 120_000);
    TestBed.tick();
    await vi.waitFor(() => expect(expire).toHaveBeenCalledTimes(1));
  });

  it('stays signed in and asks again when the renewal cannot be had now', async () => {
    renew.mockResolvedValue('later');

    clock.set(now + 120_000);
    TestBed.tick();
    await Promise.resolve();
    clock.set(now + 121_000);
    TestBed.tick();
    expect(renew).toHaveBeenCalledTimes(1);

    clock.set(now + 135_000);
    TestBed.tick();
    expect(renew).toHaveBeenCalledTimes(2);
    expect(expire).not.toHaveBeenCalled();
  });

  it('stays signed in when the last-second renewal works', async () => {
    clock.set(now + 120_000);
    TestBed.tick();
    await Promise.resolve();

    expect(renew).toHaveBeenCalled();
    expect(expire).not.toHaveBeenCalled();
  });
});

/** A token decodeJwt reads; nothing here checks its signature. */
function tokenExpiringAt(ms: number): string {
  const encode = (value: unknown) => btoa(JSON.stringify(value)).replace(/=+$/, '');
  const claims = { sub: 'x', roles: ['ROLE_ADMIN'], iat: Math.floor(Date.now() / 1000), exp: Math.floor(ms / 1000) };
  return `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode(claims)}.signature`;
}
