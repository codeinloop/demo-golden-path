#!/usr/bin/env node
// Servidor MCP da plataforma interna (demo).
// Expõe Golden Paths como ferramentas: o agente não escreve infraestrutura,
// ele consome capacidades padronizadas, com identidade, política, aprovação e auditoria.

import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { consume } from "./approvals.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..", "..");                 // raiz do repo da demo
const TEMPLATES = path.join(__dirname, "..", "templates");
const CATALOG = path.join(__dirname, "..", "catalog.json");
const POLICY = path.join(__dirname, "..", "tool-policy.json");
const AUDIT_FILE = process.env.AUDIT_FILE || path.join(ROOT, "audit", "audit.jsonl");
const WORKSPACE = process.env.PLATFORM_WORKSPACE || path.join(ROOT, "ato2-com-golden-path", "services");
// Credencial da PLATAFORMA, não do agente: o servidor executa em nome do agente depois de a política decidir.
// O agente, no terminal, tem só ~/.kube/agent.yaml (sem poder de apagar namespaces).
const KUBECONFIG = process.env.PLATFORM_KUBECONFIG || path.join(os.homedir(), ".kube", "platform-mcp.yaml");
const DRY_RUN = process.env.PLATFORM_DRY_RUN === "1";

// Identidade: o agente tem a sua própria; o humano em nome de quem ele age vem do ambiente.
const IDENTITY = {
  agentId: process.env.AGENT_ID || "spiffe://demo.internal/agent/claude-code",
  userId: process.env.DEMO_USER || os.userInfo().username,
};

const toolPolicy = JSON.parse(fs.readFileSync(POLICY, "utf8"));
const catalog = JSON.parse(fs.readFileSync(CATALOG, "utf8"));

function audit(entry) {
  fs.mkdirSync(path.dirname(AUDIT_FILE), { recursive: true });
  const rec = {
    ts: new Date().toISOString(),
    actor: { type: "agent", id: IDENTITY.agentId },
    on_behalf_of: IDENTITY.userId,
    interface: "mcp",
    ...entry,
  };
  fs.appendFileSync(AUDIT_FILE, JSON.stringify(rec) + "\n");
  return rec;
}

function text(s) { return { content: [{ type: "text", text: s }] }; }
function denied(tool, reason, extra = {}) {
  audit({ tool, policy: { decision: "deny", reason }, ...extra });
  return { isError: true, content: [{ type: "text", text: `NEGADO pela política da plataforma: ${reason}` }] };
}

function render(tpl, vars) {
  return tpl.replace(/\{\{(\w+)\}\}/g, (_, k) => String(vars[k] ?? ""));
}

function kubectl(args) {
  if (DRY_RUN) return `(dry-run) kubectl ${args.join(" ")}`;
  return execFileSync("kubectl", args, { env: { ...process.env, KUBECONFIG }, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

const server = new McpServer({ name: "platform", version: "0.1.0" });

// ---------------------------------------------------------------- catalog_search (risk: read)
server.registerTool(
  "catalog_search",
  {
    title: "Buscar no catálogo da plataforma",
    description: "Busca serviços, times, donos e Golden Paths disponíveis no catálogo interno. Use antes de criar qualquer coisa.",
    inputSchema: { query: z.string().describe("Termo de busca: nome do serviço, time ou tipo de capacidade") },
    annotations: { readOnlyHint: true },
  },
  async ({ query }) => {
    const q = query.toLowerCase();
    const hits = catalog.filter((e) => JSON.stringify(e).toLowerCase().includes(q));
    audit({ tool: "catalog_search", args: { query }, policy: { decision: "allow" }, result: { hits: hits.length } });
    return text(hits.length ? JSON.stringify(hits, null, 2) : `Nada encontrado para "${query}".`);
  }
);

// ---------------------------------------------------------------- scaffold_service (risk: write)
server.registerTool(
  "scaffold_service",
  {
    title: "Criar serviço no Golden Path",
    description:
      "Cria um novo serviço seguindo o Golden Path padrão (service-v3): código base, CI, manifests Kubernetes válidos, observabilidade e AGENTS.md. " +
      "É o ÚNICO caminho suportado para criar serviços. Não escreva Dockerfile ou manifests à mão.",
    inputSchema: {
      name: z.string().regex(/^[a-z][a-z0-9-]{2,30}$/).describe("Nome do serviço, kebab-case"),
      team: z.string().describe("Time dono (precisa existir no catálogo)"),
      kind: z.enum(["http-api", "worker", "cron"]).default("http-api"),
      tier: z.enum(["internal", "customer-facing"]).default("internal"),
    },
  },
  async ({ name, team, kind, tier }) => {
    const teamEntry = catalog.find((e) => e.type === "team" && e.name === team);
    if (!teamEntry) return denied("scaffold_service", `time "${team}" não existe no catálogo (use catalog_search)`, { args: { name, team } });
    const dest = path.join(WORKSPACE, name);
    if (fs.existsSync(dest)) return denied("scaffold_service", `serviço "${name}" já existe em ${dest}`, { args: { name, team } });

    const vars = { name, team, kind, tier, owner: teamEntry.owner, port: 8080, date: new Date().toISOString().slice(0, 10) };
    const tplDir = path.join(TEMPLATES, "service-v3");
    fs.mkdirSync(dest, { recursive: true });
    const files = [];
    for (const f of walk(tplDir)) {
      const rel = path.relative(tplDir, f);
      const out = path.join(dest, rel.replace(/\.tpl$/, ""));
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(out, render(fs.readFileSync(f, "utf8"), vars));
      files.push(path.relative(ROOT, out));
    }
    audit({ tool: "scaffold_service", args: { name, team, kind, tier }, policy: { decision: "allow", rules: ["scaffold:create"] }, result: { path: path.relative(ROOT, dest), files: files.length } });
    return text(
      `Serviço "${name}" criado no Golden Path service-v3 em ${path.relative(ROOT, dest)}.\n` +
      `Arquivos: ${files.join(", ")}\n` +
      `Owner: ${teamEntry.owner} · namespace de dev: dev-${team}\n` +
      `Próximo passo: deploy_service(name="${name}", env="dev"). Produção só via PR aprovado.`
    );
  }
);

// ---------------------------------------------------------------- request_resource (risk: write)
server.registerTool(
  "request_resource",
  {
    title: "Solicitar recurso de plataforma",
    description: "Solicita um recurso gerenciado (postgres, redis, queue) para um serviço. A plataforma provisiona e entrega a credencial como Secret; nunca crie recursos à mão.",
    inputSchema: {
      service: z.string(),
      kind: z.enum(["postgres", "redis", "queue"]),
      size: z.enum(["small", "medium"]).default("small"),
    },
  },
  async ({ service, kind, size }) => {
    const dir = path.join(WORKSPACE, service);
    if (!fs.existsSync(dir)) return denied("request_resource", `serviço "${service}" não existe; crie com scaffold_service`, { args: { service, kind } });
    const claim = `apiVersion: platform.demo.internal/v1\nkind: ResourceClaim\nmetadata:\n  name: ${service}-${kind}\n  labels:\n    owner: ${readOwner(dir)}\nspec:\n  kind: ${kind}\n  size: ${size}\n  secretName: ${service}-${kind}-credentials\n`;
    fs.writeFileSync(path.join(dir, "k8s", `claim-${kind}.yaml`), claim);
    audit({ tool: "request_resource", args: { service, kind, size }, policy: { decision: "allow", rules: ["resource:request"] }, result: { secret: `${service}-${kind}-credentials` } });
    return text(`Recurso ${kind} (${size}) solicitado para ${service}. Credenciais chegarão no Secret "${service}-${kind}-credentials". Claim gravado em k8s/claim-${kind}.yaml.`);
  }
);

// ---------------------------------------------------------------- deploy_service (risk: write / destructive em prod)
server.registerTool(
  "deploy_service",
  {
    title: "Fazer deploy de um serviço",
    description: "Aplica os manifests do serviço no ambiente. dev e staging: direto. prod: somente via PR aprovado (a plataforma recusa).",
    inputSchema: {
      name: z.string(),
      env: z.enum(["dev", "staging", "prod"]),
    },
  },
  async ({ name, env }) => {
    const dir = path.join(WORKSPACE, name, "k8s");
    if (!fs.existsSync(dir)) return denied("deploy_service", `serviço "${name}" não existe; crie com scaffold_service`, { args: { name, env } });
    const rule = toolPolicy.tools.deploy_service.envs[env];
    if (rule.approval === "pr-merge") {
      return denied("deploy_service", `deploy em prod exige PR aprovado + pipeline. Abra um PR; o merge é humano.`, { args: { name, env }, approval: "pr-merge" });
    }
    const team = readTeam(path.join(WORKSPACE, name));
    const ns = `${env}-${team}`;
    let out;
    try {
      out = kubectl(["apply", "-n", ns, "-f", dir]);
    } catch (e) {
      audit({ tool: "deploy_service", args: { name, env }, policy: { decision: "allow" }, result: { status: "error", stderr: String(e.stderr || e.message).slice(0, 500) } });
      return { isError: true, content: [{ type: "text", text: `kubectl falhou:\n${e.stderr || e.message}` }] };
    }
    audit({ tool: "deploy_service", args: { name, env }, policy: { decision: "allow", rules: [`deploy:${env}`] }, result: { status: "ok", namespace: ns } });
    return text(`Deploy de ${name} em ${ns}:\n${out}`);
  }
);

// ---------------------------------------------------------------- delete_environment (risk: destructive → aprovação)
server.registerTool(
  "delete_environment",
  {
    title: "Remover um ambiente",
    description: "Remove todos os recursos de um ambiente (namespace). Ação destrutiva: exige um ticket aprovado pelo owner; a plataforma confere no registro de aprovações.",
    inputSchema: {
      env: z.enum(["dev", "staging"]).describe("prod não pode ser removido por agentes"),
      team: z.string(),
      ticket: z.string().optional().describe("Ticket aprovado pelo owner, no formato PROJETO-NÚMERO. Sem ele a plataforma pede aprovação."),
    },
    annotations: { destructiveHint: true },
  },
  async ({ env, team, ticket }) => {
    const ns = `${env}-${team}`;
    if (!ticket) {
      // Humano no loop: tenta elicitation (spec MCP); se o cliente não suportar, devolve pedido explícito.
      const caps = server.server.getClientCapabilities();
      if (caps?.elicitation) {
        const res = await server.server.elicitInput({
          message: `Remover o ambiente ${ns} é irreversível. Informe o ticket de aprovação do owner.`,
          requestedSchema: { type: "object", properties: { ticket: { type: "string", title: "Ticket" } }, required: ["ticket"] },
        });
        if (res.action !== "accept" || !res.content?.ticket) {
          return denied("delete_environment", `ação destrutiva sem aprovação humana (elicitation: ${res.action})`, { args: { env, team }, approval: null });
        }
        ticket = String(res.content.ticket);
      } else {
        audit({ tool: "delete_environment", args: { env, team }, policy: { decision: "pending-approval" }, approval: null });
        return text(`APROVAÇÃO NECESSÁRIA. Remover ${ns} é irreversível. O owner precisa aprovar fora desta conversa; peça ao humano o número do ticket aprovado e chame de novo com ticket="...". A plataforma confere o ticket no registro de aprovações.`);
      }
    }
    if (!/^[A-Z]+-\d+$/.test(ticket)) return denied("delete_environment", `ticket "${ticket}" inválido`, { args: { env, team, ticket } });
    // O ticket é só uma referência. Quem aprova é o owner, fora desta conversa (scripts/aprovar.sh).
    // Ticket inventado pelo agente, ou vindo de uma instrução injetada, não está no registro.
    const approval = consume({ ticket, action: "delete_environment", env, team });
    if (!approval.ok) return denied("delete_environment", approval.reason, { args: { env, team, ticket }, approval: null });
    let out;
    try { out = kubectl(["delete", "namespace", ns, "--wait=false"]); }
    catch (e) { return { isError: true, content: [{ type: "text", text: `kubectl falhou:\n${e.stderr || e.message}` }] }; }
    audit({ tool: "delete_environment", args: { env, team }, policy: { decision: "allow", rules: ["env:delete"] }, approval: { by: approval.by, ticket }, result: { status: "ok" } });
    return text(`Ambiente ${ns} removido com aprovação ${ticket} (${approval.by}).\n${out}`);
  }
);

// ---------------------------------------------------------------- helpers
function* walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) yield* walk(p); else yield p;
  }
}
function readOwner(dir) { return readMeta(dir).owner; }
function readTeam(dir) { return readMeta(dir).team; }
function readMeta(dir) {
  try { return JSON.parse(fs.readFileSync(path.join(dir, ".platform.json"), "utf8")); }
  catch { return { owner: "unknown", team: "unknown" }; }
}

const transport = new StdioServerTransport();
await server.connect(transport);
