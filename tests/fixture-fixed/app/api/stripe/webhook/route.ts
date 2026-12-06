import 'server-only';
import Stripe from 'stripe';
import { createClient } from '@supabase/supabase-js';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);
const admin = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

export async function POST(req: Request) {
  const body = await req.text();
  let event: Stripe.Event;
  try {
    event = stripe.webhooks.constructEvent(
      body,
      req.headers.get('stripe-signature')!,
      process.env.STRIPE_WEBHOOK_SECRET!,
    );
  } catch {
    return new Response('bad signature', { status: 400 });
  }

  try {
    // The primary key on stripe_events makes a repeated delivery fail here, so it grants once.
    const { error: seen } = await admin.from('stripe_events').insert({ id: event.id });
    if (seen?.code === '23505') return new Response('already processed', { status: 200 });
    if (seen) throw seen;

    if (event.type === 'checkout.session.completed') {
      const session = event.data.object;
      const { error } = await admin.from('profiles').update({ plan: 'pro' }).eq('id', session.client_reference_id);
      if (error) {
        // Forget the event so Stripe's retry grants it; if even that fails, alert by hand.
        const { error: undo } = await admin.from('stripe_events').delete().eq('id', event.id);
        if (undo) console.error('grant failed and event stays recorded', event.id, undo);
        throw error;
      }
    }
    return new Response('ok', { status: 200 });
  } catch (err) {
    console.error(err);
    return new Response('failed, Stripe will retry', { status: 500 });
  }
}
