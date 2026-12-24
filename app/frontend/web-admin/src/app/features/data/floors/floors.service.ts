import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { ApiClientService } from '../../../core/http/api-client.service';
import type { Building } from '../buildings/building.model';
import type { FloorDetail, FloorLayoutRequest, VerticalCore } from './floor.model';

/** One floor of a building at a time: read it whole, save it whole. Writes are ROLE_ADMIN. */
@Injectable({ providedIn: 'root' })
export class FloorsService {
  private readonly api = inject(ApiClientService);

  building(code: string): Observable<Building> {
    return this.api.get<Building>(`/api/map/buildings/${encodeURIComponent(code)}`);
  }

  get(buildingCode: string, floorCode: string): Observable<FloorDetail> {
    return this.api.get<FloorDetail>(
      `/api/map/buildings/${encodeURIComponent(buildingCode)}/floors/${encodeURIComponent(floorCode)}`,
    );
  }

  /** Every stair, lift and ramp already tied across floors, for the codes a space can be joined to. */
  verticalCores(buildingCode: string): Observable<VerticalCore[]> {
    return this.api.get<VerticalCore[]>(`/api/map/buildings/${encodeURIComponent(buildingCode)}/vertical-cores`);
  }

  saveLayout(buildingCode: string, floorCode: string, request: FloorLayoutRequest): Observable<FloorDetail> {
    return this.api.put<FloorDetail>(
      `/api/map/buildings/${encodeURIComponent(buildingCode)}/floors/${encodeURIComponent(floorCode)}/layout`,
      request,
    );
  }
}
