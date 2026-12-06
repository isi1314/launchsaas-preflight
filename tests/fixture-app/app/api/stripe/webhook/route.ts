import Stripe from 'stripe';
import { createClient } from '@supabase/supabase-js';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);
const admin = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

export async function POST(req: Request) {
  try {
    const payload = await req.json();
    const event = stripe.webhooks.constructEvent(
      JSON.stringify(payload),
      req.headers.get('stripe-signature')!,
      process.env.STRIPE_WEBHOOK_SECRET!,
    );
    if (event.type === 'checkout.session.completed') {
      const session = event.data.object;
      await admin.from('profiles').update({ plan: 'pro' }).eq('id', session.client_reference_id);
    }
  } catch (err) {
    console.error(err);
  }
  return new Response('ok', { status: 200 });
}
