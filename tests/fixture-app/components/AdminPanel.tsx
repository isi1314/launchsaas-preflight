'use client';

import { createClient } from '@supabase/supabase-js';

// The admin screen lists every user, so it skips RLS.
const admin = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL!,
  process.env.NEXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY!,
);

export function AdminPanel() {
  async function load() {
    const { data } = await admin.from('profiles').select('*');
    return data;
  }
  return <button onClick={load}>Load users</button>;
}
