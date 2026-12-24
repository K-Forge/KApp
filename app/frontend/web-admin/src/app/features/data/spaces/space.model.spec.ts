import { describe, expect, it } from 'vitest';
import mapStyle from '../../../core/design/generated/map-style.json';
import { CATEGORY_COLORS, SPACE_CATEGORIES } from './space.model';

// #198: the portal draws with the shared map style, so the floor editor, Android and iOS agree.
describe('the category fills', () => {
  it('are the light fills of docs/design/map-style.json, for every category', () => {
    for (const category of SPACE_CATEGORIES) {
      expect(CATEGORY_COLORS[category]).toBe(mapStyle.categories[category].light.toLowerCase());
      expect(CATEGORY_COLORS[category]).toMatch(/^#[0-9a-f]{6}$/);
    }
  });

  // What the floor editor drew before #198, which the style was seeded from: nothing changes on screen.
  it('are the colours the floor editor already drew', () => {
    expect(CATEGORY_COLORS).toEqual({
      TEACHING: '#cfe0ff',
      PUBLIC_SERVICE: '#f6e2c8',
      OFFICE: '#e6dcff',
      SOCIAL: '#d6f0d8',
      FACILITIES: '#dfe4ea',
      CIRCULATION: '#fff3a8',
      OTHER: '#ffd9d4',
    });
  });
});
