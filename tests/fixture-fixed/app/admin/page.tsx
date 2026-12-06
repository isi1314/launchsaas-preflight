import 'server-only';
import { createClient } from '@supabase/supabase-js';

// Server component: the service-role key never leaves the server.
export default async function AdminPage() {
  const admin = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);
  const { data } = await admin.from('profiles').select('id, email, plan');
  return <ul>{data?.map((p) => <li key={p.id}>{p.email} ({p.plan})</li>)}</ul>;
}
