import { Injectable, inject } from '@angular/core';
import type { Observable } from 'rxjs';
import { map } from 'rxjs';
import { ApiClientService } from '../../core/http/api-client.service';
import type { DamageCategory, MaintenanceReport, MapBuilding, MapSpace, Page, QueueFilter } from './maintenance.model';

const BASE = '/api/damage-reports';

/**
 * What the maintenance desk reads (damage-reports 1.0.0 and the map's names), and nothing else.
 *
 * <p>Ids go into the path; the text and e-mails only ever come back in a body. A list's `cursor` is
 * sent back as it came and never built or kept anywhere.
 */
@Injectable({ providedIn: 'root' })
export class MaintenanceService {
  private readonly api = inject(ApiClientService);

  categories(): Observable<{ items: DamageCategory[] }> {
    return this.api.get(`${BASE}/categories`);
  }

  /** Without a state: every report, newest first. `REPORTED` is the queue to validate, oldest first. */
  queue(filter: QueueFilter, cursor: string | null): Observable<Page<MaintenanceReport>> {
    return this.api.get(`${BASE}/maintenance/reports`, { ...filter, cursor });
  }

  report(id: string): Observable<MaintenanceReport> {
    return this.api.get(`${BASE}/maintenance/reports/${encodeURIComponent(id)}`);
  }

  buildings(): Observable<MapBuilding[]> {
    return this.api.get('/api/map/buildings');
  }

  spaces(buildingCode: string, floorCode: string): Observable<MapSpace[]> {
    return this.api
      .get<{ spaces: MapSpace[] }>(`/api/map/buildings/${encodeURIComponent(buildingCode)}/floors/${encodeURIComponent(floorCode)}`)
      .pipe(map((floor) => floor.spaces));
  }
}
