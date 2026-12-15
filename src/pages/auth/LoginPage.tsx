import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { useAuth } from '@/hooks/useAuth';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { usePublicHub } from '@/hubs/usePublicHub';
import { appUrl } from '@/hubs/resolveHub';
import { AppLogo } from '@/components/shared/AppLogo';

// Sign in, "register interest" (the hub's programmes) and password reset.
export default function LoginPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [isRegister, setIsRegister] = useState(false);
  const [isForgot, setIsForgot] = useState(false);
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [programId, setProgramId] = useState('');
  const [programs, setPrograms] = useState<{ id: string; program_name: string }[]>([]);
  const [loading, setLoading] = useState(false);
  const { signIn } = useAuth();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const { slug, displayName } = usePublicHub();
  const nextPath = searchParams.get('next') || '/';
  const title = displayName ?? 'Sign in';

  useEffect(() => {
    if (!isRegister || !slug || programs.length) return;
    supabase.rpc('get_public_programs', { p_slug: slug })
      .then(({ data }) => setPrograms((data as { id: string; program_name: string }[] | null) || []));
  }, [isRegister, slug, programs.length]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    try {
      if (isForgot) {
        const { error } = await supabase.auth.resetPasswordForEmail(email, {
          redirectTo: appUrl('/reset-password'),
        });
        if (error) throw error;
        toast.success('Password reset email sent! Check your inbox.');
        setIsForgot(false);
      } else if (isRegister && slug) {
        // Self-registration creates a CRM lead, not an account — the account is created from the
        // enrollment completion link once an admin converts the lead.
        const program = programs.find(p => p.id === programId);
        const { data, error } = await supabase.functions.invoke('capture-lead', {
          body: {
            hub_slug: slug,
            full_name: fullName,
            email,
            phone,
            source: 'website',
            source_detail: program ? `LMS sign-up — interested in ${program.program_name}` : 'LMS sign-up',
          },
        });
        if (error || data?.error) throw new Error(data?.error || error?.message);
        toast.success("Thanks! We've received your details — our team will contact you to complete your enrollment.");
        setFullName(''); setPhone(''); setProgramId(''); setEmail('');
        setIsRegister(false);
      } else {
        const { error } = await signIn(email, password);
        if (error) throw error;
        navigate(nextPath);
      }
    } catch (err: any) {
      toast.error(err.message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-background p-4">
      <div className="w-full max-w-md animate-fade-in">
        <div className="text-center mb-8">
          <h1><AppLogo className="mx-auto h-12" /><span className="sr-only">{title}</span></h1>
          <p className="text-muted-foreground mt-2">Invoicing & Enrollment System</p>
        </div>

        <div className="glass-card rounded-2xl p-8">
          <h2 className="text-xl font-heading font-semibold mb-2">
            {isForgot ? 'Reset Password' : isRegister ? 'Register Interest' : 'Sign In'}
          </h2>
          {isRegister && (
            <p className="text-sm text-muted-foreground mb-6">
              Leave your details and our team will reach out to complete your enrollment and set up your account.
            </p>
          )}
          {!isRegister && <div className="mb-4" />}

          <form onSubmit={handleSubmit} className="space-y-4">
            {isRegister && (
              <div>
                <Label htmlFor="fullName">Full Name</Label>
                <Input id="fullName" value={fullName} onChange={(e) => setFullName(e.target.value)} placeholder="John Doe" required className="mt-1.5" />
              </div>
            )}
            <div>
              <Label htmlFor="email">Email</Label>
              <Input id="email" name="email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="you@example.com" required className="mt-1.5" />
            </div>
            {isRegister && (
              <>
                <div>
                  <Label htmlFor="phone">Phone Number</Label>
                  <Input id="phone" type="tel" value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="080..." required className="mt-1.5" />
                </div>
                <div>
                  <Label>Programme of interest (optional)</Label>
                  <Select value={programId} onValueChange={setProgramId}>
                    <SelectTrigger className="mt-1.5"><SelectValue placeholder="Not sure yet" /></SelectTrigger>
                    <SelectContent>
                      {programs.map(p => <SelectItem key={p.id} value={p.id}>{p.program_name}</SelectItem>)}
                    </SelectContent>
                  </Select>
                </div>
              </>
            )}
            {!isForgot && !isRegister && (
              <div>
                <Label htmlFor="password">Password</Label>
                <Input id="password" name="password" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="••••••••" required minLength={6} className="mt-1.5" />
              </div>
            )}
            {isRegister && (
              <p className="text-xs text-muted-foreground">
                We use these details only to contact you about enrolling. See our{' '}
                <Link to="/privacy" target="_blank" className="text-primary hover:underline">privacy notice</Link>.
              </p>
            )}
            <Button type="submit" className="w-full" disabled={loading}>
              {loading ? 'Loading...' : isForgot ? 'Send Reset Link' : isRegister ? 'Submit' : 'Sign In'}
            </Button>
          </form>

          {!isRegister && !isForgot && (
            <button type="button" onClick={() => setIsForgot(true)} className="text-sm text-primary hover:underline mt-4 block text-center w-full">
              Forgot your password?
            </button>
          )}

          {isForgot ? (
            <p className="text-sm text-center mt-4 text-muted-foreground">
              <button type="button" onClick={() => setIsForgot(false)} className="text-primary font-medium hover:underline">Back to Sign In</button>
            </p>
          ) : slug ? (
            <p className="text-sm text-center mt-4 text-muted-foreground">
              {isRegister ? 'Already have an account?' : `New to ${title}?`}{' '}
              <button type="button" onClick={() => setIsRegister(!isRegister)} className="text-primary font-medium hover:underline">
                {isRegister ? 'Sign In' : 'Register interest'}
              </button>
            </p>
          ) : null}
          <p className="mt-6 text-center text-xs">
            <Link to="/privacy" className="text-muted-foreground hover:underline">Privacy notice</Link>
          </p>
        </div>
      </div>
    </div>
  );
}
