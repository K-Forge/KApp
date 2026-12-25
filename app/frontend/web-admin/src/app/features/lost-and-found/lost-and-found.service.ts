import { Injectable, inject } from '@angular/core';
import type { Observable } from 'rxjs';
import { ApiClientService } from '../../core/http/api-client.service';
import type {
  Category,
  ClaimStatus,
  Delivery,
  HandInCode,
  ItemHistory,
  ItemStatus,
  Page,
  ReceptionClaim,
  ReceptionItem,
} from './lost-and-found.model';

const BASE = '/api/lost-and-found';

/**
 * Every call the Reception desk makes (lost-and-found 1.0.3), and nothing else.
 *
 * <p>Ids go into the path; descriptions, reasons, e-mails and codes only ever travel in a body. A
 * list's `cursor` is sent back as it came and never built or kept anywhere.
 */
@Injectable({ providedIn: 'root' })
export class LostAndFoundService {
  private readonly api = inject(ApiClientService);

  categories(): Observable<{ items: Category[] }> {
    return this.api.get(`${BASE}/categories`);
  }

  // These two operations declare no request body: the contract's mock answers 415 to one, even `{}`.

  /** A new one-time code for a finder. The code is in this answer and nowhere else. */
  issueHandInCode(): Observable<HandInCode> {
    return this.api.post(`${BASE}/reception/handin-codes`, null);
  }

  items(filter: { status?: ItemStatus; categoryCode?: string; cursor?: string | null; limit?: number } = {}): Observable<Page<ReceptionItem>> {
    return this.api.get(`${BASE}/reception/items`, filter);
  }

  history(itemId: string): Observable<ItemHistory> {
    return this.api.get(`${BASE}/reception/items/${encodeURIComponent(itemId)}/history`);
  }

  /** `PENDING` when no status is given: the queue, oldest first. `CONFIRMED` lists who waits to collect. */
  claims(filter: { status?: ClaimStatus; cursor?: string | null; limit?: number } = {}): Observable<Page<ReceptionClaim>> {
    return this.api.get(`${BASE}/reception/claims`, filter);
  }

  confirm(claimId: string): Observable<ReceptionClaim> {
    return this.api.post(`${BASE}/reception/claims/${encodeURIComponent(claimId)}/confirm`, null);
  }

  reject(claimId: string, reason: string): Observable<ReceptionClaim> {
    return this.api.post(`${BASE}/reception/claims/${encodeURIComponent(claimId)}/reject`, { reason: reason.trim() });
  }

  release(claimId: string, reason: string): Observable<ReceptionClaim> {
    return this.api.post(`${BASE}/reception/claims/${encodeURIComponent(claimId)}/release`, { reason: reason.trim() });
  }

  /** The code is what closes the delivery: the answer says which claim that was. */
  deliver(code: string): Observable<Delivery> {
    return this.api.post(`${BASE}/reception/deliveries`, { code });
  }
}
