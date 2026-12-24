import { t } from '../../../core/i18n/i18n.service';
import { PORTAL_PERMISSIONS } from '../../../core/auth/permissions';

/**
 * How the Users page names and draws each role. An account holds exactly one profile role, which
 * decides what the app shows, and any number of permissions, which open this portal: the page shows
 * them in two columns, never mixed (#245).
 */
export interface RoleMeta {
  role: string;
  /** English source of the name; `t()` gives the Spanish. */
  label: string;
  /** A 24 x 24 stroke path. */
  icon: string;
  /** The badge colour, from styles.css. */
  tone: 'primary' | 'success' | 'warning' | 'danger' | 'neutral';
}

export const PROFILE_META: RoleMeta[] = [
  { role: 'ROLE_STUDENT', label: /* i18n */ 'Student', icon: 'M22 10 12 5 2 10l10 5 10-5zM6 12v5c3 2 9 2 12 0v-5', tone: 'success' },
  { role: 'ROLE_PROFESSOR', label: /* i18n */ 'Professor', icon: 'M3 4h18v12H3zM8 20l4-4 4 4M7 8h6M7 11h10', tone: 'primary' },
  { role: 'ROLE_STAFF', label: /* i18n */ 'Administrative staff', icon: 'M4 7h16v12H4zM9 7V5h6v2M4 12h16', tone: 'neutral' },
  {
    role: 'ROLE_UNASSIGNED',
    label: /* i18n */ 'No role',
    icon: 'M12 22a10 10 0 100-20 10 10 0 000 20zM9.5 9a2.5 2.5 0 015 0c0 2-2.5 2-2.5 4M12 17h.01',
    tone: 'warning',
  },
];

export const PERMISSION_META: RoleMeta[] = [
  { role: 'ROLE_ADMIN', label: /* i18n */ 'Administration', icon: 'M12 2l8 4v6c0 5-3.4 8.6-8 10-4.6-1.4-8-5-8-10V6l8-4z', tone: 'danger' },
  { role: 'ROLE_RECEPTION', label: /* i18n */ 'Reception', icon: 'M3 7a2 2 0 012-2h14a2 2 0 012 2v10a2 2 0 01-2 2H5a2 2 0 01-2-2zM3 11h18M7 15h4', tone: 'primary' },
  { role: 'ROLE_MAINTENANCE', label: /* i18n */ 'Maintenance', icon: 'M14.7 6.3a4 4 0 00-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 005.4-5.4l-2.6 2.6-2.4-.6-.6-2.4z', tone: 'neutral' },
  { role: 'ROLE_MODERATION', label: /* i18n */ 'Moderation', icon: 'M4 22V4M4 4h12l-2 4 2 4H4', tone: 'neutral' },
  {
    role: 'ROLE_WELLBEING',
    label: /* i18n */ 'Bienestar',
    icon: 'M20.8 4.6a5.5 5.5 0 00-7.8 0L12 5.7l-1-1.1a5.5 5.5 0 00-7.8 7.8L12 21l8.8-8.6a5.5 5.5 0 000-7.8z',
    tone: 'success',
  },
];

const BY_ROLE = new Map([...PROFILE_META, ...PERMISSION_META].map((meta) => [meta.role, meta]));

/** The one profile role among an account's roles; `ROLE_UNASSIGNED` when it holds none. */
export function profileOf(roles: readonly string[]): RoleMeta {
  return PROFILE_META.find((meta) => roles.includes(meta.role)) ?? PROFILE_META[3];
}

/** The account's permissions, in the contract's order. */
export function permissionsOf(roles: readonly string[]): RoleMeta[] {
  return PERMISSION_META.filter((meta) => roles.includes(meta.role));
}

export function permissionRoles(roles: readonly string[]): string[] {
  return PORTAL_PERMISSIONS.filter((role) => roles.includes(role));
}

/** A role's name in the portal's language. */
export function roleName(role: string): string {
  const meta = BY_ROLE.get(role);
  return meta ? t(meta.label) : role.replace(/^ROLE_/, '');
}

/** "ana.ruiz@konradlorenz.edu.co" as "ana.ruiz@…": the local part says who it is, the domain is the same for nearly everybody. */
export function shortEmail(email: string): string {
  const at = email.indexOf('@');
  return at > 0 ? `${email.slice(0, at)}@…` : email;
}
