import { describe, expect, it } from 'vitest';
import { actorText, codeGroups, eventLabel, placeText, statusLabel } from './desk-format';

const ID = '3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73';

describe('desk-format', () => {
  it('groups a code in fours, to be read aloud', () => {
    expect(codeGroups('K7QM2XRP')).toEqual(['K7QM', '2XRP']);
  });

  it('writes the place by its names, as far as it goes', () => {
    expect(placeText({ buildingCode: 'EC', buildingName: 'Edificio Central', floorName: 'Piso 2', spaceName: null })).toBe('Edificio Central · Piso 2');
  });

  it('shows a status or an event it does not know as it arrived', () => {
    expect(statusLabel('LOST_IN_SPACE')).toBe('LOST_IN_SPACE');
    expect(eventLabel('SOMETHING_NEW')).toBe('SOMETHING_NEW');
    expect(statusLabel('IN_STORAGE')).toBe('In storage');
  });

  it('names who did it only where the kind of event says so', () => {
    expect(actorText({ type: 'CLAIM_CONFIRMED', actorId: ID })).toBe('Reception · account 3f8a1c2e');
    expect(actorText({ type: 'DELIVERED', actorId: ID })).toContain('Reception');
    expect(actorText({ type: 'CLAIM_SUBMITTED', actorId: ID })).toContain('The claimant');
  });

  it('does not guess for a hand-in or a cancellation: either could be two different people', () => {
    expect(actorText({ type: 'HANDED_IN', actorId: ID })).toBe('account 3f8a1c2e');
    expect(actorText({ type: 'CLAIM_CANCELLED', actorId: ID })).toBe('account 3f8a1c2e');
  });
});
