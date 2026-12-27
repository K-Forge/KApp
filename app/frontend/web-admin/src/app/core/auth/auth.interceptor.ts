import { HttpErrorResponse, HttpInterceptorFn, HttpRequest } from '@angular/common/http';
import { inject } from '@angular/core';
import { Router } from '@angular/router';
import { catchError, from, of, switchMap, throwError } from 'rxjs';
import { AuthService } from './auth.service';
import { isTokenExpired } from './jwt.util';
import { TokenStore } from './token.store';

/**
 * The endpoints that establish an identity rather than use one.
 *
 * <p>None of them takes a bearer token, and sending a stale one turns a perfectly good request
 * into a 401 before the handler ever runs. On the login form that was very visible: with an
 * expired token still in localStorage, the first sign-in attempt failed with "Authentication
 * required" - your correct password, rejected, blamed on you - and only the second worked,
 * because the 401 below had cleared the token by then. Tokens last an hour, so everybody met
 * this every day.
 */
const UNAUTHENTICATED_PATHS = [
  '/auth/login',
  '/auth/sign-in-options',
  '/auth/microsoft',
  '/auth/refresh',
  '/auth/logout',
  '/auth/register',
  '/auth/verify',
  '/auth/visitor-passes/',
  '/.well-known/jwks.json',
];

function establishesIdentity(url: string): boolean {
  return UNAUTHENTICATED_PATHS.some((path) => url.includes(path));
}

function withToken<T>(req: HttpRequest<T>, token: string): HttpRequest<T> {
  return req.clone({ setHeaders: { Authorization: `Bearer ${token}` } });
}

function refused(err: unknown): boolean {
  return err instanceof HttpErrorResponse && err.status === 401;
}

/**
 * Attaches the bearer token to every outgoing request that takes one, and reacts to a 401 the
 * same way everywhere. A session that can be renewed is renewed once and the request sent again.
 * It is over when the server refuses the renewal, or refuses the new token too: then it is cleared
 * and the portal returns to login, instead of staying half-signed-in with stale data behind failed
 * requests. A renewal that could not be had now keeps the session. The error still propagates, so
 * the screen that made the call (the login form included) can show its own message.
 */
export const authInterceptor: HttpInterceptorFn = (req, next) => {
  const tokenStore = inject(TokenStore);
  const router = inject(Router);
  const auth = inject(AuthService);

  const token = tokenStore.raw();
  const takesToken = !establishesIdentity(req.url);
  const signOut = () => {
    const claims = tokenStore.decoded()?.claims;
    const expired = !!claims && isTokenExpired(claims);
    tokenStore.clear();
    if (!router.url.startsWith('/login')) {
      router.navigateByUrl(expired ? '/login?reason=expired' : '/login');
    }
  };

  return next(token && takesToken ? withToken(req, token) : req).pipe(
    catchError((err: unknown) => {
      if (!refused(err)) {
        return throwError(() => err);
      }
      // A wrong current password is also a 401, and renewing would not make it right.
      if (!token || !takesToken || req.url.includes('/auth/password') || !tokenStore.refreshToken()) {
        signOut();
        return throwError(() => err);
      }
      // Somebody else may have renewed while this request was on its way.
      const current = tokenStore.raw();
      const renewal = current && current !== token ? of('renewed' as const) : from(auth.renew());
      return renewal.pipe(
        switchMap((outcome) => {
          const renewed = tokenStore.raw();
          if (outcome === 'renewed' && renewed) {
            return next(withToken(req, renewed)).pipe(
              catchError((again: unknown) => {
                if (refused(again)) {
                  signOut();
                }
                return throwError(() => again);
              }),
            );
          }
          // Already cleared when the refusal of the renewal itself came through here.
          if (outcome === 'ended' && tokenStore.raw()) {
            signOut();
          }
          return throwError(() => err);
        }),
      );
    }),
  );
};
