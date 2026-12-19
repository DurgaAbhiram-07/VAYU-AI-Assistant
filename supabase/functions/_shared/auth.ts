import { createClient, type SupabaseClient, type User } from 'npm:@supabase/supabase-js@2';
import { errorResponse } from './cors.ts';

export interface AuthContext {
  user: User;
  supabase: SupabaseClient;
}

export async function requireAuthenticatedUser(
  req: Request,
): Promise<{ auth?: AuthContext; response?: Response }> {
  const authHeader = req.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return {
      response: errorResponse(
        'unauthorized',
        'Authentication required. Please sign in again.',
        401,
      ),
    };
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  if (!supabaseUrl || !supabaseAnonKey) {
    return {
      response: errorResponse(
        'server_misconfigured',
        'Backend environment configuration is missing.',
        500,
      ),
    };
  }

  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    global: {
      headers: { Authorization: authHeader },
    },
  });

  const token = authHeader.replace('Bearer ', '').trim();
  const { data: { user }, error } = await supabase.auth.getUser(token);
  if (error || !user) {
    return {
      response: errorResponse(
        'unauthorized',
        'Invalid or expired user session. Please sign in again.',
        401,
      ),
    };
  }

  return { auth: { user, supabase } };
}
