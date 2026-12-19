import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';

const MAX_REQUESTS_PER_MINUTE = 15;
export const MAX_PROMPT_LENGTH = 1500;
export const MAX_UPLOAD_BYTES = 12 * 1024 * 1024;
export const ALLOWED_ASPECT_RATIOS = ['1:1', '3:4', '4:3', '9:16', '16:9'] as const;

export async function checkUserBurstLimit(
  supabase: SupabaseClient,
  userId: string,
): Promise<{ allowed: boolean; count: number }> {
  const since = new Date(Date.now() - 60_000).toISOString();
  const { count, error } = await supabase
    .from('image_generations')
    .select('id', { count: 'exact', head: true })
    .eq('user_id', userId)
    .gte('created_at', since);

  if (error) {
    // Allow if count check momentarily fails rather than locking out user,
    // while provider limits still apply.
    return { allowed: true, count: 0 };
  }

  const recentCount = count ?? 0;
  return {
    allowed: recentCount < MAX_REQUESTS_PER_MINUTE,
    count: recentCount,
  };
}

export function assertOwnedStoragePath(userId: string, path: string): boolean {
  const clean = path.trim();
  if (!clean || clean.includes('..') || clean.startsWith('/')) {
    return false;
  }
  return clean.startsWith(`${userId}/`);
}

export function decodeBase64Bytes(base64Raw: string): Uint8Array {
  const stripped = base64Raw.includes(',')
    ? base64Raw.split(',')[1]
    : base64Raw;
  const bin = atob(stripped);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

export function encodeBytesToBase64(bytes: Uint8Array): string {
  let binary = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}
