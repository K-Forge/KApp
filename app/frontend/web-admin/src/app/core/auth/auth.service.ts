import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { Injectable, inject, signal } from '@angular/core';
import { Router } from '@angular/router';
import { Observable, catchError, firstValueFrom, tap, throwError } from 'rxjs';
import { ApiConfigService } from '../config/api-config.service';
import { parseApiError } from '../http/api-error.util';
import { AppHttpError } from '../http/api-http-error';
import type { TokenResponse } from './auth.model';
import { PORTAL_PERMISSIONS } from './permissions';
import { TokenStore } from './token.store';

/**
 * How a renewal went. `later` is one that could not be had now - too many requests, a server or
 * network failing - and says nothing about the session: only the server's `401` or `403` ends it.
 */
export type Renewal = 'renewed' | 'ended' | 'later';

/** How long to wait before asking again when the server does not say. */
const DEFAULT_RETRY_MS = 15_000;

function retryDelayMs(err: unknown): number {
  const seconds = err instanceof HttpErrorResponse ? Number(err.headers.get('Retry-After')) : NaN;
  return Number.isFinite(seconds) && seconds > 0 ? seconds * 1000 : DEFAULT_RETRY_MS;
}

/**
 * Deliberately bypasses ApiClientService: login is the one call the app makes with no token to
 * attach, and it is also where a bad base URL first becomes visible, so its errors go through
 * the same AppHttpError/ApiError path as everything else rather than a special case.
 */

@Injectable({ providedIn: 'root' })
export class AuthService {
  private readonly http = inject(HttpClient);
  private readonly config = inject(ApiConfigService);
  private readonly tokenStore = inject(TokenStore);
  private readonly router = inject(Router);
  private renewal: Promise<Renewal> | null = null;
  private readonly blocked = signal<number | null>(null);

  /** When a renewal that could not be had may be asked for again; null while nothing is wrong. */
  readonly blockedUntil = this.blocked.asReadonly();

  login(email: string, password: string): Observable<TokenResponse> {
    // The portal is for accounts with a permission: the server refuses any other here, before it
    // offers to replace a temporary password - a student's is replaced in the app, not here.
    return this.http.post<TokenResponse>(`${this.config.baseUrl()}/auth/login`, { email, password, allowedRoles: PORTAL_PERMISSIONS }).pipe(
      tap((response) => this.tokenStore.start(response)),
      catchError((err) => throwError(() => new AppHttpError(parseApiError(err)))),
    );
  }

  /**
   * A temporary password an administrator issued, swapped for the person's own: the server
   * answers as login does, so the session starts with the new password.
   */
  changePassword(email: string, currentPassword: string, newPassword: string): Observable<TokenResponse> {
    return this.http
      .post<TokenResponse>(`${this.config.baseUrl()}/auth/password`, { email, currentPassword, newPassword, allowedRoles: PORTAL_PERMISSIONS })
      .pipe(
      tap((response) => this.tokenStore.start(response)),
      catchError((err) => throwError(() => new AppHttpError(parseApiError(err)))),
    );
  }

  /**
   * Swaps the refresh token for a new access token and the next refresh token.
   *
   * <p>One renewal at a time, in this tab and across the portal's tabs: the server rotates the
   * refresh token, so a second request with the same one would read as a stolen copy and revoke
   * the whole session. Callers that ask while a renewal is under way get that one's answer; a tab
   * that waited while another renewed takes that tab's tokens instead of asking again.
   *
   * @returns `ended` when there is nothing to renew with or the server refused (signed out
   *          elsewhere, deactivated, or past its 12 hours)
   */
  renew(): Promise<Renewal> {
    // The server said when to come back (Retry-After): until then nothing is asked of it.
    if (Date.now() < (this.blocked() ?? 0)) {
      return Promise.resolve('later');
    }
    if (!this.renewal) {
      const held = this.tokenStore.refreshToken();
      this.renewal = withRenewalLock(() => this.refresh(held)).finally(() => (this.renewal = null));
    }
    return this.renewal;
  }

  private async refresh(held: string | null): Promise<Renewal> {
    this.tokenStore.reload();
    const refreshToken = this.tokenStore.refreshToken();
    if (!refreshToken) {
      return 'ended';
    }
    if (refreshToken !== held) {
      // Another tab renewed while this one waited: its tokens are this tab's now.
      this.blocked.set(null);
      return 'renewed';
    }
    try {
      const response = await firstValueFrom(
        this.http.post<TokenResponse>(`${this.config.baseUrl()}/auth/refresh`, { refreshToken }),
      );
      this.tokenStore.start(response);
      this.blocked.set(null);
      return 'renewed';
    } catch (err) {
      if (err instanceof HttpErrorResponse && (err.status === 401 || err.status === 403)) {
        this.blocked.set(null);
        return 'ended';
      }
      this.blocked.set(Date.now() + retryDelayMs(err));
      return 'later';
    }
  }

  /**
   * Ends the session on the server and here, and leaves the portal.
   *
   * <p>The fallback is not defensive padding. `/login` is a lazily loaded route, and its chunk
   * is named by content hash - so after a deploy, a tab that has been open since before it
   * cannot fetch that chunk any more. The router then cancels the navigation and resolves
   * `false`, which left the token cleared and the person still sitting inside the portal: no
   * session, every call failing, and no way out but a manual reload. A full document navigation
   * both gets them to the sign-in page and fetches the build that actually exists.
   */
  logout(): void {
    const refreshToken = this.tokenStore.refreshToken();
    if (refreshToken) {
      // Revoked on the server, so the session cannot be renewed from a copy. Always 204, and
      // signing out does not wait on it: a gateway that is down must not keep anybody in.
      this.http.post(`${this.config.baseUrl()}/auth/logout`, { refreshToken }).subscribe({ error: () => undefined });
    }
    this.tokenStore.clear();
    this.leaveFor({});
  }

  /**
   * Ends a session whose token has run out, the moment it does, and says so on the sign-in
   * page - which then brings the person back to the page they were on.
   *
   * <p>Waiting for the next call to come back `401` left the portal showing everything the dead
   * token had read, for as long as nobody clicked anything: a list of users on an unattended
   * screen, with a red "expired" badge over it.
   */
  expire(): void {
    const returnUrl = this.router.url;
    this.tokenStore.clear();
    this.leaveFor(returnUrl.startsWith('/login') ? { reason: 'expired' } : { reason: 'expired', returnUrl });
  }

  private leaveFor(queryParams: Record<string, string>): void {
    this.router
      .navigate(['/login'], { queryParams })
      .then((navigated) => {
        if (!navigated) {
          this.hardRedirectToLogin(queryParams);
        }
      })
      .catch(() => this.hardRedirectToLogin(queryParams));
  }

  private hardRedirectToLogin(queryParams: Record<string, string>): void {
    const query = new URLSearchParams(queryParams).toString();
    window.location.assign(query ? `/login?${query}` : '/login');
  }
}

/**
 * Runs a renewal holding the portal's one renewal lock, so two tabs never send the same refresh
 * token. Browsers without the Web Locks API run it as is; the storage event still keeps the tabs
 * in step there.
 */
function withRenewalLock<T>(work: () => Promise<T>): Promise<T> {
  const locks = typeof navigator === 'undefined' ? undefined : navigator.locks;
  return locks ? locks.request('kapp-admin:renewal', work) : work();
}
