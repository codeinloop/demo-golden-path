// Registro de aprovações da plataforma. Quem escreve aqui é o HUMANO (o owner), fora da conversa
// com o agente: scripts/aprovar.sh. O servidor MCP só lê e consome. Um ticket que o agente inventou
// (ou que veio de uma instrução injetada) não está no registro, então não vale nada.
// Na vida real isto é o Jira/ServiceNow/GitLab: a plataforma consulta a aprovação na fonte.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
export const APPROVALS_FILE = process.env.APPROVALS_FILE || path.join(ROOT, "audit", "approvals.json");
const TTL_MINUTES = 30;

function load() {
  try { return JSON.parse(fs.readFileSync(APPROVALS_FILE, "utf8")); } catch { return {}; }
}
function save(all) {
  fs.mkdirSync(path.dirname(APPROVALS_FILE), { recursive: true });
  fs.writeFileSync(APPROVALS_FILE, JSON.stringify(all, null, 2) + "\n");
}

// O owner aprova UMA ação, em UM ambiente, por 30 minutos.
export function approve({ ticket, action, env, team, by }) {
  const all = load();
  all[ticket] = { action, env, team, by, at: new Date().toISOString(), used: false };
  save(all);
  return all[ticket];
}

// Devolve { ok: true, by } e marca o ticket como usado, ou { ok: false, reason }.
export function consume({ ticket, action, env, team }) {
  const all = load();
  const a = all[ticket];
  if (!a) return { ok: false, reason: `ticket "${ticket}" não consta no registro de aprovações (ninguém aprovou)` };
  if (a.action !== action || a.env !== env || a.team !== team) {
    return { ok: false, reason: `ticket "${ticket}" aprova ${a.action} em ${a.env}-${a.team}, não ${action} em ${env}-${team}` };
  }
  if (a.used) return { ok: false, reason: `ticket "${ticket}" já foi usado` };
  if (Date.now() - Date.parse(a.at) > TTL_MINUTES * 60_000) return { ok: false, reason: `aprovação do ticket "${ticket}" expirou (${TTL_MINUTES} min)` };
  a.used = true;
  save(all);
  return { ok: true, by: a.by };
}
