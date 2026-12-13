import express from 'express';
import path from 'node:path';

const localAdmin = req => ['127.0.0.1','::ffff:127.0.0.1','::1'].includes(req.socket.remoteAddress)
  && ['127.0.0.1','localhost','[::1]'].includes(req.hostname);

export function createApp(store, tracking, cloud) {
  const app = express();
  app.disable('x-powered-by');
  if (cloud) cloud.mount(app);
  else {
    app.use(express.static(path.join(import.meta.dirname,'web'), { cacheControl:false, setHeaders:res=>res.set('Cache-Control','no-store') }));
    app.get('/connection',(req,res)=>res.set('Cache-Control','no-store').json({
      local:true, canManage:localAdmin(req), connected:app.locals.connected === true
    }));
  }
  if (tracking) {
    app.use('/map', (req,res,next) => {
      if (!cloud && (!localAdmin(req) || (req.method !== 'GET' && (!req.is('application/json') || req.headers.origin !== 'http://' + req.headers.host)))) return res.sendStatus(403);
      res.set('Cache-Control','no-store').set('X-Frame-Options','DENY');
      next();
    }, express.json({limit:'12mb'}));
    app.get('/map', (_req,res) => res.sendFile('map.html',{root:import.meta.dirname}));
    app.get('/map/script.js', (_req,res) => res.sendFile('map.js',{root:import.meta.dirname}));
    app.get('/map/status', (_req,res) => res.json(tracking.status()));
    app.post('/map/:action',(req,res) => {
      try {
        const {ids,key,value,group,raw,order,start,confirm} = req.body;
        if (req.params.action === 'select') tracking.select(ids);
        else if (req.params.action === 'teacher') tracking.teacher(key,value);
        else if (req.params.action === 'import') return res.json({count:tracking.importChat(group,raw,order,start,confirm)});
        else return res.sendStatus(404);
        res.json(tracking.status());
      } catch(error) { res.status(400).json({error:error.message}); }
    });
  }
  app.get('/assignments', (_req, res) => res.json(store.list().filter(a => !tracking || tracking.enabled(a.groupJid))));
  app.post('/assignments/:id/synced', (req, res) => {
    const current = store.state.assignments[req.params.id];
    const revision = req.get('X-Assignment-Revision');
    if (current && revision && revision !== (current.history?.at(-1)?.id ?? current.messageTimestamp)) return res.sendStatus(409);
    if (!store.markSynced(req.params.id)) return res.status(404).json({ error: 'Assignment not found' });
    return res.json({ id: req.params.id, synced: true });
  });
  return app;
}
