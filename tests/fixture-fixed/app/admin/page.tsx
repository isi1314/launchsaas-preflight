import 'server-only';
import { notFound } from 'next/navigation';
import { createClient } from '@supabase/supabase-js';
import { getUser } from '@/lib/auth';

// Server component: the service-role key never leaves the server, and only admins get past the check.
export default async function AdminPage() {
  const user = await getUser();
  if (!user || user.app_metadata?.role !== 'admin') notFound();

  const admin = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);
  const { data } = await admin.from('profiles').select('id, email, plan');
  return <ul>{data?.map((p) => <li key={p.id}>{p.email} ({p.plan})</li>)}</ul>;
}
