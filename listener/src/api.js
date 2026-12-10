import express from 'express';

export function createApp(store) {
  const app = express();
  app.disable('x-powered-by');
  app.use(express.json({ limit: '16kb' }));
  app.get('/assignments', (_req, res) => res.json(store.list()));
  app.post('/assignments/:id/synced', (req, res) => {
    if (!store.markSynced(req.params.id)) return res.status(404).json({ error: 'Assignment not found' });
    return res.json({ id: req.params.id, synced: true });
  });
  return app;
}
