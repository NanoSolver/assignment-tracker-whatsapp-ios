import fs from 'node:fs';
import path from 'node:path';

export class AssignmentStore {
  constructor(filePath) {
    this.filePath = filePath;
    this.state = { processedIds: {}, assignments: {} };
    if (fs.existsSync(filePath)) {
      const parsed = JSON.parse(fs.readFileSync(filePath, 'utf8'));
      if (!parsed || typeof parsed !== 'object' || !parsed.processedIds || !parsed.assignments) {
        throw new Error(`Invalid store file: ${filePath}`);
      }
      this.state = parsed;
    }
  }

  hasProcessed(id) {
    return Object.hasOwn(this.state.processedIds, id);
  }

  recordProcessed(id, assignment = null) {
    this.state.processedIds[id] = new Date().toISOString();
    if (assignment) this.state.assignments[assignment.id] = { ...assignment, synced: false };
    this.save();
  }

  list() {
    return Object.values(this.state.assignments).sort((a, b) => a.dueDateISO.localeCompare(b.dueDateISO));
  }

  markSynced(id) {
    if (!Object.hasOwn(this.state.assignments, id)) return false;
    this.state.assignments[id].synced = true;
    this.save();
    return true;
  }

  save() {
    fs.mkdirSync(path.dirname(this.filePath), { recursive: true });
    const temporary = `${this.filePath}.tmp`;
    fs.writeFileSync(temporary, JSON.stringify(this.state, null, 2), { mode: 0o600 });
    fs.renameSync(temporary, this.filePath);
  }
}
