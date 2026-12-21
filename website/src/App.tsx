import { useEffect, useMemo, useState } from "react";
import { createClient, type SupabaseClient, type User } from "@supabase/supabase-js";
import {
  Activity, Bell, Bookmark, Compass, Film, Heart, Home, LogOut, MessageCircle,
  MoreHorizontal, Plus, Search, Send, Settings, Share2, Sparkles, UserRound,
  Users, X, Image as ImageIcon, Play, LoaderCircle
} from "lucide-react";

type Post = Record<string, any>;
const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const supabaseKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;
const db: SupabaseClient | null = supabaseUrl && supabaseKey ? createClient(supabaseUrl, supabaseKey, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
}) : null;

const nav = [
  { id: "home", label: "For you", icon: Home },
  { id: "following", label: "Following", icon: Users },
  { id: "reels", label: "Reels", icon: Film },
  { id: "explore", label: "Explore", icon: Compass },
  { id: "inbox", label: "Inbox", icon: MessageCircle },
  { id: "profile", label: "Profile", icon: UserRound },
];

function Mark() {
  return <div className="brand"><div className="brand-mark"><Activity size={22} strokeWidth={2.8}/></div><span>pulse</span></div>;
}
function Auth({ onDone }: { onDone: (u: User) => void }) {
  const [mode,setMode] = useState<"login"|"signup">("login");
  const [email,setEmail] = useState(""); const [password,setPassword] = useState("");
  const [busy,setBusy] = useState(false); const [error,setError] = useState(""); const [notice,setNotice] = useState(""); const [age,setAge] = useState(""); const [accepted,setAccepted] = useState(false);
  async function submit(e: React.FormEvent) {
    e.preventDefault(); if (!db) return; setBusy(true); setError(""); setNotice("");
    try {
      if (mode === "login") {
        const {data,error} = await db.auth.signInWithPassword({email:email.trim(),password});
        if (error) throw error; if (data.user) onDone(data.user);
      } else {
        const years=Number(age); if(!Number.isInteger(years)||years<13||years>120) throw new Error("Enter your age to continue."); if(!accepted) throw new Error("Please accept the Pulse Privacy Policy to create an account."); const {data,error} = await db.auth.signUp({email:email.trim(),password,options:{data:{privacy_version:"2026-10-17",privacy_accepted:true,signup_age:years}}});
        if (error) throw error;
        if (data.user && data.session) onDone(data.user);
        else setNotice("Check your email for the confirmation code to finish creating your account.");
      }
    } catch (e) { setError(e instanceof Error ? e.message : "Could not sign in. Please try again."); }
    finally { setBusy(false); }
  }
  return <main className="auth-page"><section className="auth-art"><Mark/><div className="auth-copy"><span className="eyebrow">YOUR WORLD. YOUR RHYTHM.</span><h1>Everything you love.<br/><em>All in one Pulse.</em></h1><p>Share moments, find your people, watch what moves you and stay close to every conversation.</p><div className="orbit"><span/><span/><span/><div className="orbit-core"><Activity size={48}/></div></div></div><div className="auth-foot">A place for your people.</div></section><section className="auth-form-wrap"><form className="auth-card" onSubmit={submit}><div className="mobile-brand"><Mark/></div><span className="eyebrow">{mode === "login" ? "WELCOME BACK" : "JOIN THE MOMENT"}</span><h2>{mode === "login" ? "Sign in to Pulse" : "Create your Pulse account"}</h2><p className="muted">Your conversations and your community, together.</p><label>Email address<input type="email" required autoComplete="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="you@example.com"/></label><label>Password<input type="password" required minLength={6} autoComplete={mode === "login" ? "current-password" : "new-password"} value={password} onChange={e=>setPassword(e.target.value)} placeholder="At least 6 characters"/></label>{mode==="signup"&&<><label>Your age<input type="number" min="13" max="120" required value={age} onChange={e=>setAge(e.target.value)} placeholder="Age"/></label><label className="consent"><input type="checkbox" checked={accepted} onChange={e=>setAccepted(e.target.checked)}/> I agree to the <a href="https://github.com/iszyisrael04-art/pulse-messenger/blob/main/lib/privacy_policy.dart" target="_blank" rel="noreferrer">Pulse Privacy Policy</a>.</label></>}{error && <div className="alert error">{error}</div>}{notice && <div className="alert">{notice}</div>}<button className="primary full" disabled={busy}>{busy ? <LoaderCircle className="spin" size={18}/> : null}{mode === "login" ? "Sign in" : "Create account"}</button><p className="switch">{mode === "login" ? "New to Pulse?" : "Already have an account?"} <button type="button" onClick={()=>{setMode(mode==="login"?"signup":"login");setError("");setNotice("");}}>{mode === "login" ? "Create account" : "Sign in"}</button></p><small>By continuing, you agree to use Pulse respectfully and keep your account secure.</small></form></section></main>;
}
function App() {
  const [user,setUser] = useState<User|null>(null); const [section,setSection] = useState("home");
  const [posts,setPosts] = useState<Post[]>([]); const [loading,setLoading] = useState(false);
  const [error,setError] = useState(""); const [profile,setProfile] = useState<Post|null>(null);
  const [search,setSearch] = useState(""); const [mediaUrls,setMediaUrls] = useState<Record<string,string>>({});
  const [liked,setLiked] = useState<Record<string,boolean>>({}); const [busyPost,setBusyPost] = useState("");
  const [caption,setCaption] = useState(""); const [file,setFile] = useState<File|null>(null); const [creating,setCreating] = useState(false);
  useEffect(()=>{ if (!db) return; db.auth.getSession().then(({data})=>setUser(data.session?.user ?? null)); const {data:{subscription}}=db.auth.onAuthStateChange((_event,session)=>setUser(session?.user??null)); return ()=>subscription.unsubscribe(); },[]);
  const title = useMemo(()=>nav.find(n=>n.id===section)?.label ?? "For you",[section]);
  async function loadFeed() {
    if (!db || !user) return; setLoading(true); setError("");
    try {
      const mode = section === "following" ? "following" : "discovery";
      const kind = section === "reels" ? "reel" : "all";
      const {data,error} = await db.rpc("pulse_social_feed",{p_mode:mode,p_kind:kind,p_author:null,p_before:null,p_cursor:null,p_limit:12});
      if (error) throw error;
      const rows = Array.isArray(data) ? data as Post[] : [];
      setPosts(rows);
      const urls: Record<string,string> = {};
      for (const post of rows) {
        const media = Array.isArray(post.media) ? post.media : [];
        for (const item of media.slice(0,3)) {
          const path = item?.cover_path || item?.path;
          if (path && !urls[path]) {
            const result = await db.storage.from("pulse-social").createSignedUrl(path,300);
            if (result.data?.signedUrl) urls[path] = result.data.signedUrl;
          }
        }
      }
      setMediaUrls(urls);
    } catch(e) { setError(e instanceof Error ? e.message : "Pulse couldn't load the feed."); }
    finally { setLoading(false); }
  }
  useEffect(()=>{ if (user && ["home","following","reels"].includes(section)) void loadFeed(); },[user,section]);
  useEffect(()=>{ if (!db || !user) return; void (async()=>{ try { const {data,error}=await db.rpc("pulse_social_profile",{p_user:user.id}); if(!error&&data) setProfile(data as Post); } catch { /* Profile can be loaded again when the user returns. */ } })(); },[user]);
  async function toggleLike(post: Post) {
    if (!db) return; const id=String(post.id); const next=!(liked[id] ?? Boolean(post.viewer_liked));
    setLiked(v=>({...v,[id]:next})); setBusyPost(id);
    const {error}=await db.rpc("pulse_social_action",{p_id:id,p_action:"like",p_enabled:next});
    if(error) { setLiked(v=>({...v,[id]:!next})); setError(error.message); }
    setBusyPost("");
  }
  async function createPost(e: React.FormEvent) {
    e.preventDefault(); if (!db || !user || !file) return; setCreating(true); setError("");
    try {
      const postId=crypto.randomUUID(); const safe=file.name.replace(/[^A-Za-z0-9._-]/g,"_");
      const path=user.id+"/"+postId+"/"+crypto.randomUUID()+"-"+safe;
      const access = await db.rpc("pulse_social_upload_access", { p_bytes: file.size });
      if (access.error) throw access.error;
      if ((access.data as Post)?.allowed !== true) {
        throw new Error("This file is not allowed by your Pulse upload limits.");
      }
      const { error: uploadError } = await db.storage
        .from("pulse-social")
        .upload(path, file, { contentType: file.type, upsert: false });
      if(uploadError) throw uploadError;
      const {error:postError}=await db.rpc("pulse_social_write_options",{p_id:postId,p_kind:"post",p_body:caption,p_media:[{path,kind:file.type.startsWith("video/")?"video":"image",mime:file.type}],p_audience:"public",p_draft:false,p_allow_download:true});
      if(postError) throw postError;
      setCaption(""); setFile(null); setSection("home"); await loadFeed();
    } catch(e) { setError(e instanceof Error ? e.message : "Post could not be published."); }
    finally { setCreating(false); }
  }
  async function signOut() { await db?.auth.signOut(); setPosts([]); setProfile(null); }
  if (!db) return <div className="config-error"><Mark/><h1>One quick setup step</h1><p>Pulse Web needs the existing Supabase project URL and publishable key as website environment variables.</p><code>VITE_SUPABASE_URL</code><code>VITE_SUPABASE_PUBLISHABLE_KEY</code><p>Never add a Supabase service-role key to this website.</p></div>;
  if (!user) return <Auth onDone={setUser}/>;
  return <div className="app-shell">
    <aside className="sidebar"><Mark/><div className="side-label">MENU</div><nav>{nav.map(item=>{const Icon=item.icon;return <button key={item.id} className={section===item.id?"nav-item active":"nav-item"} onClick={()=>setSection(item.id)}><Icon size={20}/><span>{item.label}</span>{item.id==="inbox"&&<i className="nav-dot"/>}</button>;})}</nav><button className="create-side" onClick={()=>setSection("create")}><Plus size={19}/> Create post</button><div className="sidebar-bottom"><div className="mini-user"><div className="avatar">{(profile?.display_name||user.email||"P").slice(0,1).toUpperCase()}</div><div><b>{profile?.display_name||"Your Pulse"}</b><small>@{profile?.username||user.email?.split("@")[0]}</small></div></div><button className="icon-button" title="Sign out" onClick={signOut}><LogOut size={18}/></button></div></aside>
    <main className="main-area"><header className="topbar"><div className="mobile-brand"><Mark/></div><div className="searchbox"><Search size={17}/><input value={search} onChange={e=>setSearch(e.target.value)} placeholder="Search people, posts and sounds"/></div><button className="icon-button" aria-label="Notifications"><Bell size={20}/></button><button className="top-create" onClick={()=>setSection("create")}><Plus size={17}/> Create</button></header>
      <div className="content-grid"><section className="feed-column"><div className="page-heading"><div><span className="eyebrow">THE PULSE COMMUNITY</span><h1>{section==="create"?"Create a post":section==="profile"?"Your profile":section==="inbox"?"Your inbox":title}</h1><p>{section==="home"?"A little of everything, picked for you.":section==="following"?"The people and creators you follow.":section==="reels"?"Short videos made to move you.":"Your Pulse space."}</p></div><button className="round-action" onClick={()=>void loadFeed()} title="Refresh"><Activity size={18}/></button></div>
      {section==="create" ? <form className="composer" onSubmit={createPost}><h3>Share a moment</h3>{error&&<div className="alert error">{error}</div>}<textarea value={caption} onChange={e=>setCaption(e.target.value)} placeholder="What's happening in your world?"/><label className="upload-pick"><ImageIcon size={20}/><span>{file?file.name:"Add a photo or video"}</span><input type="file" accept="image/*,video/*" onChange={e=>setFile(e.target.files?.[0]??null)}/></label><button className="primary" disabled={!file||creating}>{creating?"Publishing…":"Publish post"}</button></form>
      : section==="profile" ? <div className="profile-card"><div className="profile-cover"/><div className="profile-details"><div className="avatar big">{(profile?.display_name||"P").slice(0,1).toUpperCase()}</div><h2>{profile?.display_name||"Your Pulse profile"}</h2><p>@{profile?.username||"pulse_user"}</p><span>{profile?.bio||"Your story starts here."}</span><div className="stats"><b>{profile?.followers_count??0}<small>Followers</small></b><b>{profile?.following_count??0}<small>Following</small></b></div></div></div>
      : section==="inbox" ? <div className="empty-state"><MessageCircle size={36}/><h3>Your conversations belong here</h3><p>Inbox is being connected to Pulse chat services for the web experience.</p></div>
      : section==="explore" ? <div className="empty-state"><Compass size={36}/><h3>Find your next favourite</h3><p>Search and discovery tools are coming into the web workspace.</p><button className="primary" onClick={()=>setSection("home")}>Back to your feed</button></div>
      : <>{error&&<div className="alert error">{error}</div>}{loading&&<div className="loading"><LoaderCircle className="spin"/> Loading your feed…</div>}{!loading&&posts.length===0&&!error&&<div className="empty-state"><Sparkles size={34}/><h3>Your feed is ready for its first moment</h3><p>When people share on Pulse, their posts will appear here.</p><button className="primary" onClick={()=>setSection("create")}>Create the first post</button></div>}<div className="posts">{posts.map(post=>{const media=Array.isArray(post.media)?post.media:[];const first=media[0];const path=first?.cover_path||first?.path;const isLiked=liked[String(post.id)]??Boolean(post.viewer_liked);return <article className="post-card" key={post.id}><div className="post-head"><div className="avatar">{(post.display_name||post.author_name||post.username||"P").slice(0,1).toUpperCase()}</div><div className="post-author"><b>{post.display_name||post.author_name||"Pulse creator"}</b><small>@{post.username||"pulse_creator"} · {post.created_at?new Date(post.created_at).toLocaleDateString():"Just now"}</small></div><button className="icon-button"><MoreHorizontal size={20}/></button></div>{post.body&&<p className="post-caption">{post.body}</p>}{path&&<div className="post-media">{first.kind==="video"?<video src={mediaUrls[path]} controls playsInline preload="metadata"/>:<img src={mediaUrls[path]} alt="Pulse post"/>}{first.kind==="video"&&<span className="media-tag"><Play size={12}/> VIDEO</span>}</div>}<div className="post-actions"><button className={isLiked?"liked":""} onClick={()=>void toggleLike(post)} disabled={busyPost===String(post.id)}><Heart size={19} fill={isLiked?"currentColor":"none"}/><span>{(Number(post.likes_count)||0)+(isLiked&&!post.viewer_liked?1:!isLiked&&post.viewer_liked?-1:0)}</span></button><button><MessageCircle size={19}/><span>{post.comments_count||0}</span></button><button><Share2 size={19}/><span>Share</span></button><button className="save-action"><Bookmark size={19}/></button></div></article>;})}</div></>}
      </section><aside className="right-rail"><div className="welcome-card"><span className="eyebrow">WELCOME TO PULSE</span><h3>Your people.<br/>Your moments.</h3><p>One place to connect, create and keep up with what matters.</p><div className="welcome-wave"><Activity size={44}/><Sparkles size={17}/></div></div><div className="rail-card"><div className="rail-title"><b>Quick links</b><MoreHorizontal size={18}/></div><button onClick={()=>setSection("reels")}><Film size={17}/> Watch Reels</button><button onClick={()=>setSection("following")}><Users size={17}/> Following feed</button><button onClick={()=>setSection("profile")}><UserRound size={17}/> Your profile</button></div><div className="rail-note">Pulse Web · Built to feel like home, on every screen.</div></aside></div>
    </main><nav className="mobile-nav">{nav.filter(n=>["home","reels","create","inbox","profile"].includes(n.id)).map(n=>{const Icon=n.icon;return <button key={n.id} className={section===n.id?"selected":""} onClick={()=>setSection(n.id)}><Icon size={21}/><small>{n.label}</small></button>;})}</nav>
  </div>;
}
export default App;
