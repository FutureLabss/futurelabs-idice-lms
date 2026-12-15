// Who is signed in. Roles are per hub and come from useHub() (src/hubs/HubProvider):
// useHub().hasRole('owner', 'admin') replaces the old global isAdmin / isSuperadmin.
import { createContext, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { Session, User } from '@supabase/supabase-js';
import { supabase } from '@/lib/supabase';
import { resolveHub, hubUrl, rootUrl } from '@/hubs/resolveHub';

// Sign-ins are recorded in the hub of the host they happen on (the audit trigger
// takes the request's hub); on the root domain there is no hub, so nothing is logged.
function logAuthEvent(action: 'user_login' | 'user_logout', userId: string, email?: string) {
  supabase.from('audit_logs').insert({
    user_id: userId,
    action,
    entity_type: 'auth',
    entity_id: userId,
    details: { email: email ?? null },
  } as never).then(() => {});
}

interface AuthContextType {
  user: User | null;
  session: Session | null;
  loading: boolean;
  signIn: (email: string, password: string) => Promise<{ error: Error | null }>;
  signUp: (email: string, password: string, fullName: string) => Promise<{ error: Error | null }>;
  signOut: () => Promise<void>;
}

const AuthContext = createContext<AuthContextType | undefined>(undefined);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [session, setSession] = useState<Session | null>(null);
  const [loading, setLoading] = useState(true);
  const currentUserRef = useRef<{ id: string; email?: string } | null>(null);

  useEffect(() => {
    let initialised = false;

    supabase.auth.getSession().then(({ data: { session } }) => {
      setSession(session);
      setUser(session?.user ?? null);
      currentUserRef.current = session?.user ? { id: session.user.id, email: session.user.email } : null;
      setLoading(false);
      initialised = true;
    }).catch(() => setLoading(false));

    const { data: { subscription } } = supabase.auth.onAuthStateChange((event, session) => {
      if (!initialised) return;
      setSession(session);
      setUser(session?.user ?? null);

      const prevUserId = currentUserRef.current?.id;
      const newUserId = session?.user?.id;
      if (newUserId && newUserId !== prevUserId) {
        if (event === 'SIGNED_IN') logAuthEvent('user_login', newUserId, session!.user.email);
        currentUserRef.current = { id: newUserId, email: session!.user.email };
      } else if (!newUserId && prevUserId) {
        if (event === 'SIGNED_OUT') logAuthEvent('user_logout', prevUserId, currentUserRef.current?.email);
        currentUserRef.current = null;
      }
    });

    return () => subscription.unsubscribe();
  }, []);

  const signIn = async (email: string, password: string) => {
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    return { error: error as Error | null };
  };

  // The confirmation link brings the person back to the host they signed up on.
  const signUp = async (email: string, password: string, fullName: string) => {
    const host = resolveHub();
    const { error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: { full_name: fullName },
        emailRedirectTo: host.kind === 'hub' ? hubUrl(host.slug, '/') : rootUrl('/hubs'),
      },
    });
    return { error: error as Error | null };
  };

  const signOut = async () => {
    await supabase.auth.signOut();
  };

  const value = useMemo<AuthContextType>(() => ({
    user, session, loading, signIn, signOut, signUp,
  // signIn/signOut/signUp are defined once and never change
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }), [user, session, loading]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used within AuthProvider');
  return context;
}
