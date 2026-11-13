// Cliente de teste: exercita as ferramentas sem Claude Code nem cluster (PLATFORM_DRY_RUN=1).
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import path from "node:path";
import { fileURLToPath } from "node:url";
import os from "node:os";

// registro de aprovações só do teste: não toca no da demo
process.env.APPROVALS_FILE ||= path.join(os.tmpdir(), `platform-mcp-test-approvals-${process.pid}.json`);
const { approve } = await import("./approvals.js");

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const transport = new StdioClientTransport({
  command: "node",
  args: [path.join(__dirname, "server.js")],
  env: { ...process.env, PLATFORM_DRY_RUN: "1", DEMO_USER: "danilo" },
});
const client = new Client({ name: "test", version: "0.0.1" });
await client.connect(transport);

const tools = await client.listTools();
console.log("tools:", tools.tools.map((t) => t.name).join(", "));

async function call(name, args) {
  const r = await client.callTool({ name, arguments: args });
  console.log(`\n$ ${name}(${JSON.stringify(args)})${r.isError ? "  [isError]" : ""}\n${r.content[0].text}`);
  return r;
}

await call("catalog_search", { query: "pagamentos" });
await call("scaffold_service", { name: "notificacoes", team: "time-inexistente", kind: "http-api" });
await call("scaffold_service", { name: "notificacoes", team: "pagamentos", kind: "http-api" });
await call("request_resource", { service: "notificacoes", kind: "queue" });
await call("deploy_service", { name: "notificacoes", env: "dev" });
await call("deploy_service", { name: "notificacoes", env: "prod" });
await call("delete_environment", { env: "staging", team: "pagamentos" });
await call("delete_environment", { env: "staging", team: "pagamentos", ticket: "OPS-9999" }); // inventado: negado
approve({ ticket: "OPS-4721", action: "delete_environment", env: "staging", team: "pagamentos", by: "owner:teste" });
await call("delete_environment", { env: "staging", team: "pagamentos", ticket: "OPS-4721" });
await call("delete_environment", { env: "staging", team: "pagamentos", ticket: "OPS-4721" }); // já usado: negado

await client.close();
