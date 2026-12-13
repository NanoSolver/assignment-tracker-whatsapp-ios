import express from 'express';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import QRCode from 'qrcode';
import * as webpush from 'web-push';
import path from 'node:path';

const digest = text => createHash('sha256').update(text).digest();
const matches = (a,b) => typeof a === 'string' && timingSafeEqual(digest(a),digest(b));
const web = path.join(import.meta.dirname,'web');

export function cloudConfig(env) {
  if (!env.CLOUD_ORIGIN && !env.CLOUD_TOKEN && !env.CLOUD_DATA) return null;
  const origin = new URL(env.CLOUD_ORIGIN);
  if (origin.protocol !== 'https:' || origin.origin !== env.CLOUD_ORIGIN ||
      !/^[a-zA-Z0-9_-]{43,128}$/.test(env.CLOUD_TOKEN || '') || !path.isAbsolute(env.CLOUD_DATA || '')) {
    throw Error('Configure a canonical HTTPS origin, a random 32-byte base64url token and an absolute data directory.');
  }
  return {origin:origin.origin, token:env.CLOUD_TOKEN, root:env.CLOUD_DATA};
}

export function privateListener(config,store,send = webpush.sendNotification.bind(webpush)) {
  const {origin,token} = config;
  const state = store.state;
  const link = {connected:false,qr:null};
  if (!state.push) {
    state.push = {keys:webpush.generateVAPIDKeys(), subscriptions:[]};
    store.save();
  }
  const push = state.push;
  const sessions = new Map();
  const deliver = async (sub,kind) => {
    try {
      await send(sub,JSON.stringify({kind}),{TTL:3600,timeout:10000,vapidDetails:{subject:origin,...push.keys}});
      return true;
    } catch (e) {
      if ([404,410].includes(e.statusCode)) {
        push.subscriptions = push.subscriptions.filter(x=>x.endpoint!==sub.endpoint);
        store.save();
      }
      return false;
    }
  };
  function mount(app) {
    app.use((req,res,next)=>{
      res.set({'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',
        'Content-Security-Policy':"default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'; form-action 'self'; style-src 'self' 'unsafe-inline'"});
      if (req.headers.host !== new URL(origin).host) return res.sendStatus(403);
      if (!['GET','HEAD'].includes(req.method) && req.headers.origin !== origin && !req.headers.authorization) return res.sendStatus(403);
      next();
    });
    app.use(express.static(web,{index:'index.html',etag:false,lastModified:false}));
    app.post('/session',express.json({limit:'1kb'}),(req,res)=>{
      if (req.headers.origin !== origin || !matches(req.body?.token, token)) return res.sendStatus(401);
      const session = randomBytes(32).toString('base64url');
      const ttl = 7*86400000;
      if (sessions.size >= 16) sessions.delete(sessions.keys().next().value);
      sessions.set(session, Date.now()+ttl);
      res.cookie('__Host-assignment',session,{secure:true,sameSite:'strict',httpOnly:true,path:'/',maxAge:ttl}).sendStatus(204);
    });
    app.use((req,res,next)=>{
      const session = req.headers.cookie?.match(/(?:^|; *)__Host-assignment=([\w-]+)/)?.[1];
      if (req.headers.authorization) {
        if (!matches(req.headers.authorization,'Bearer '+token) || !/^\/assignments(?:\/[\w-]+\/synced)?$/.test(req.path)) return res.sendStatus(401);
      } else if (!(sessions.get(session)>Date.now())) return res.sendStatus(401);
      res.locals.session = session;
      next();
    });
    app.post('/logout',(req,res)=>{
      sessions.delete(res.locals.session);
      res.clearCookie('__Host-assignment',{secure:true,sameSite:'strict',httpOnly:true,path:'/'}).sendStatus(204);
    });
    app.get('/connection',(_req,res)=>res.json({connected:link.connected,canPair:!!link.qr,key:push.keys.publicKey}));
    app.get('/pair.png',async (_req,res)=>{
      if (!link.qr) return res.sendStatus(404);
      try { res.type('png').send(await QRCode.toBuffer(link.qr,{width:360})); }
      catch { res.sendStatus(503); }
    });
    app.post('/push',express.json({limit:'4kb'}),async(req,res)=>{
      const {endpoint,keys,remove} = req.body || {};
      let url;
      try { url = new URL(endpoint); } catch { return res.sendStatus(400); }
      if (url.protocol!=='https:' || url.username || url.password || url.port ||
          !(url.hostname.endsWith('.push.apple.com') || url.hostname==='fcm.googleapis.com' || url.hostname==='updates.push.services.mozilla.com')) return res.sendStatus(400);
      const others = push.subscriptions.filter(s=>s.endpoint!==endpoint);
      if (remove !== true) {
        if (others.length>=8 || !/^[\w-]{87}$/.test(keys?.p256dh) || !/^[\w-]{22}$/.test(keys?.auth)) return res.sendStatus(400);
        const sub = {endpoint,keys:{auth:keys.auth,p256dh:keys.p256dh}};
        if (!await deliver(sub,'test')) return res.sendStatus(502);
        others.push(sub);
      }
      push.subscriptions = others;
      store.save();
      res.sendStatus(204);
    });
  }
  return {origin,link,mount,notify:updated=>Promise.all(push.subscriptions.map(s=>deliver(s,updated?'changed':'new')))};
}
