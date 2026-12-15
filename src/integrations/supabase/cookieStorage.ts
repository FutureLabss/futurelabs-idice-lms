// Auth session storage in chunked, host-only cookies (single host, so no Domain
// attribute). A session can exceed one cookie's 4 KB, so the URL-encoded value
// is split over several cookies.

export const AUTH_STORAGE_KEY = 'lms-auth';
const CHUNK = 3500;   // characters of the already-encoded value per cookie
const MAX_AGE = 60 * 60 * 24 * 365;

function cookieAttributes(): string {
  const secure = window.location.protocol === 'https:' ? '; Secure' : '';
  return `; Path=/; SameSite=Lax${secure}`;
}

function readCookie(name: string): string | null {
  const hit = document.cookie.split('; ').find((c) => c.startsWith(`${name}=`));
  return hit ? hit.slice(name.length + 1) : null;
}

function writeCookie(name: string, value: string, maxAge: number) {
  document.cookie = `${name}=${value}; Max-Age=${maxAge}${cookieAttributes()}`;
}

export interface AuthStorage {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

/** Auth storage in chunked host-only cookies. */
export const cookieStorage: AuthStorage = {
  getItem(key) {
    const count = Number(readCookie(`${key}.n`) ?? 0);
    if (!count) return null;
    let value = '';
    for (let i = 0; i < count; i++) {
      const part = readCookie(`${key}.${i}`);
      if (part === null) return null;   // a missing chunk = no usable session
      value += part;
    }
    return decodeURIComponent(value);
  },
  setItem(key, value) {
    cookieStorage.removeItem(key);
    // encode first, then split: chunk sizes are what the browser actually stores
    const encoded = encodeURIComponent(value);
    const parts = Math.max(1, Math.ceil(encoded.length / CHUNK));
    for (let i = 0; i < parts; i++) writeCookie(`${key}.${i}`, encoded.slice(i * CHUNK, (i + 1) * CHUNK), MAX_AGE);
    writeCookie(`${key}.n`, String(parts), MAX_AGE);
  },
  removeItem(key) {
    const count = Number(readCookie(`${key}.n`) ?? 0);
    for (let i = 0; i < Math.max(count, 1); i++) writeCookie(`${key}.${i}`, '', 0);
    writeCookie(`${key}.n`, '', 0);
  },
};
