# Pulse Web

Responsive web companion for the existing Pulse Supabase project. It is an additional client; it does not replace the Flutter Android or Windows apps or modify existing accounts and data.

## Local development

```sh
cd website
npm install
cp .env.example .env.local
npm run dev
```

Set these browser-safe variables in `.env.local`:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_PUBLISHABLE_KEY`

Use the same Supabase project as Pulse. Never put a service-role key in browser code.

## Current web foundation

- Responsive desktop sidebar and mobile bottom navigation
- Existing Supabase email/password authentication
- Discovery and Following feed via the existing `pulse_social_feed` RPC
- Signed media previews from the existing `pulse-social` storage bucket
- Like actions through the existing `pulse_social_action` RPC
- Profile overview and a photo/video publishing starter

Inbox, Reels playback polish, comments, full profile editing, channel/community tools, LIVE, calls, notifications and username/phone OTP parity remain follow-up web work. Native app behavior remains unchanged.
